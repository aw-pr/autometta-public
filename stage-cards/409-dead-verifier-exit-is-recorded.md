# Stage card 409: A verifier that dies without a verdict leaves its exit status

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/409-dead-verifier-exit-is-recorded
- **Source:** Weekly backlog, 23 December 2026. Taken up under the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261117-fc38
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 408-automatic-retry-after-reap
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** scripts/lib/verifier_exit_wake.py, scripts/tick.sh, schemas/attempt-ledger.json, docs/observability.md, scripts/dead-verifier-exit-is-recorded-contract-smoke.sh
- **Pairing rationale:** Sol 6.2 at medium effort: one more event from an observer that already runs, and one log line. Opus 5.6 judges it from the other family. No Check needs the process table or the network.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 23 December 2026, read-only at `0aa49ec1`; findings folded in at the commit titled "card(409): fold in the cold read": the record survives a tick that reached the dead verifier first, with `late` as its case, `schema` tests all five fields, the log sentence is compared whole, and criteria 3 and 5 claim only what their cases show.

## Surfacing concern

On 17 November a verifier of contract-crawler card 31 vanished during a test command. It left no verdict and its log gave no reason, so nobody could tell a crash from a kill, and the third such dispatch used up the verifier allowance (P-20261117-fc38). The tick still learns only that the process is gone. On macOS a detached observer, `scripts/lib/verifier_exit_wake.py`, already waits for each single verifier of an enabled subscriber to end, and then throws away how it ended.

## Objective

When a verifier ends without a report, its exit status or signal is in the stage's attempt ledger, and the tick log gives it before another verifier starts.

## Inputs (read these in your own context)

- `scripts/dead-verifier-exit-is-recorded-contract-smoke.sh` (frozen). Read it first.
- `scripts/lib/verifier_exit_wake.py`, whole.
- `scripts/lib/attempt_ledger.py`: `append`.
- `scripts/tick.sh`: `_process_repo_locked`, where a dead verifier with no artefact is accounted for before the next dispatch.
- `schemas/attempt-ledger.json`; `docs/observability.md`, "Stage attempt ledger".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/lib/verifier_exit_wake.py`: ask kqueue for the exit status with the exit, and append one `verifier_exited` event when the observed role is `verifier` and `state/verifiers/<stage>.json` does not exist.
2. `scripts/tick.sh`: one log line for a dead verifier without an artefact, before its spend is accounted and another is started.
3. `schemas/attempt-ledger.json`: the event. `docs/observability.md`: its row in the event table.

| How the verifier ended | `exit_status` | `signal` | The tick log says |
| --- | --- | --- | --- |
| It exited with N | N | null | `exit status N` |
| Signal N ended it | null | N | `signal N` |
| Before the observer could watch, or the kernel would not give the status | null | null | `exit not observed` |
| No observer ran | no event | no event | `exit not observed` |

## Constraints

- The event carries `pid`, `identity` and `started_at` from the registration, and `exit_status` and `signal` from the table. All five are required by the schema. Its key is made from the PID and the registered start.
- The log line reads `verifier <pid> for <stage> ended without a verdict: ...` and names `state/logs/<stage>-verifier.log`.
- `NOTE_EXITSTATUS` is `0x04000000` in the system header, and Python does not name it. If the kernel refuses it, watch for the exit alone.
- The record does not depend on the tick. If the timer's tick finds the dead verifier before the observer has recorded it, the tick says `exit not observed` and goes on, and the observer still appends the event.
- Recording is advisory. A record that cannot be written does not stop the scan request, and the observer still changes no stage state.
- No attempt, cap, refund, re-dispatch or stall rule changes. Refusals and configuration faults, which the tick already explains, keep their own lines.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/dead-verifier-exit-is-recorded-contract-smoke.sh
- green: bash scripts/dead-verifier-exit-is-recorded-contract-smoke.sh quiet
- green: bash scripts/verifier-tick-wake-smoke.sh
- green: bash scripts/attempt-ledger-contract-smoke.sh
- green: bash scripts/verifier-attempt-cap-smoke.sh

## Acceptance criteria

The worker and the verifier run all five Checks from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The end is recorded (P-20261117-fc38).** `status`, `signal`, `gone` and `status_refused`: one event for each row of the table, from a real process and the real observer. `late`: the event is there although the tick had already cleared the PID. `schema`: the ledger validates and the schema requires the fields.
2. **The tick says it before it starts another verifier.** `status`, `signal`, `gone` and `unwatched`.
3. **No other end is recorded as this event, and the wake-up stands.** Check 2: a verifier with a report and a worker leave no `verifier_exited`, and a ledger that cannot be written does not cost the scan request.
4. **Guidance.** `docs` finds the row. The verifier reads it against the table.
5. **The neighbours stand.** Checks 3 to 5 are green: the wake-up, the ledger and the verifier cap. The verifier reads the diff and confirms that no attempt, cap, refund, re-dispatch or stall rule changed.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/dead-verifier-exit-is-recorded-contract-smoke.sh`
- **Assertions digest:** `sha256:0535404a6bf4fbbbf2a98e8e42bfaf0ceafa7e5808cbe67bcf7161886980fbb1`
- **Oracle proof:** At `b5ac7700`, which holds card 363 and not cards 390, 407 and 408, Check 1 exits 1. First failure, `status: exit:7: the ledger records nothing`. The eight cases for new behaviour are red, and the control `quiet` passes. All nine pass on a disposable stand-in on that base, on the host (`both409b.log`) and in the Codex workspace sandbox (`sb409b.log`). Nineteen altered stand-ins each turned their named case red (`mut409b.log`). At `5994a536` ten existing smokes on wake-ups, attempts and verifier caps exit 0 on the base and on the stand-in (`regbase409.log`, `reg409.log`). The logs are author scratch, not committed.
- **Residual risk:** The recorded process is the dispatch wrapper, so a signal that ended only the CLI inside it can appear as `exit status 137` rather than `signal 9`. Panel members have no observer. Apple documents the status as given to a parent; it was given for unrelated processes of the same user on this host, and if a later system stops that, the event says null. The cause of the 17 November death stays unknown.
- **Preparation receipt:** Harness card. The kernel's behaviour was probed before the design was fixed. Base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Holding a stage after an unexplained death, which the proposal also asks for: that would change when a verifier is re-dispatched. Exit records for workers, fixers and referees. `scripts/spawn-verifier.sh`, which needs no change.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair, for one event, one log line and a test with real processes. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3 with `jsonschema` on macOS. Repositories and agents are disposable stand-ins. No network or live credentials.
