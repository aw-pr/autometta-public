# Stage card 407: A fix loop waits for its pipeline tail's worker, and a refused repair says why

## Metadata

- **Authored:** 2026-12-23
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/407-fix-loop-waits-for-pipeline-tail
- **Source:** Weekly backlog, 23 December 2026. Taken up under the operator's words of 23 December 2026: "I'l take you recomednatios on what to run and you can run it /yolo if anything does noeed approval, cardit and i'll approve when i return."
- **Proposal:** P-20261222-5dac
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 390-unwatched-fleet-escalates
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** scripts/tick.sh, scripts/lib/reassessment.py, scripts/escalations.sh, schemas/state.yaml.json, schemas/attempt-ledger.json, docs/tick-loop.md, scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh
- **Pairing rationale:** Astra 6.3 at high effort, one tier up, because the change joins the two hardest state machines in the tick, the fix loop and the pipeline pair, and a wrong order loses a tail's work or stops a repo. Opus 5.6 judges it from the other family. No Check needs the process table, a socket or the network.
- **Open decisions:** none
- **Cold read:** pending, parent

## Surfacing concern

On 22 December card 355 failed verification on an implementation defect while its pipeline tail, card 357, was still in progress. The tick opened the fix loop, and 83 seconds later closed it as `fix-refused` with no rounds run (P-20261222-5dac). `scripts/lib/reassessment.py` refuses any repair while another stage is in progress. The reason went to neither the tick log, the attempt ledger nor the escalation.

Waiting alone would not cure it. While a loop is open the tick does nothing else for the repo, so a returned tail stays `in_progress`, and the pair record is a second refusal ("resolve the prior integration first"). That second refusal also stops every tail that fails after its head has landed.

## Objective

A loop whose stage is in a pipeline pair gets its rounds. It starts none while the tail's worker runs, and goes ahead once that worker has returned. When a repair is refused, the reason reaches the log, the ledger and the chat.

## Inputs (read these in your own context)

- `scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh` (frozen). Read it first.
- `scripts/tick.sh`: `_process_repo_locked` where it finds an open loop, `fix_loop_drive`, `fix_loop_referee_handoff`, `fix_loop_close`, `supervise_worker_clock`, `redact_stage_paths` and `pipeline_after_head_resolution`.
- `scripts/lib/reassessment.py`: `main`, from `loop_open` to the predecessor check.
- `scripts/escalations.sh`: `escalations_scan`.
- `docs/tick-loop.md`, "Fix loop".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/tick.sh`: the wait, and the recorded refusal.
2. `scripts/lib/reassessment.py`: for an open loop only, the stage's own pair no longer refuses its repair.
3. `scripts/escalations.sh`: the escalation of a `verifier_failed` stage gives the recorded refusal.
4. `schemas/state.yaml.json` and `schemas/attempt-ledger.json`: the new field.
5. `docs/tick-loop.md`, "Fix loop": the wait and the field `fix_loop.refusal`.

| When the tick reaches an open loop | Result |
| --- | --- |
| Another stage in progress has a live worker | Start, collect and close nothing. Log one line that names both stages. Enforce that worker's wall clock and silence limit, as is done today for a stacked dependant. The fire charges a work tick |
| The other stage is a stacked dependant still on its snapshot | As today: it does not hold the loop |
| The only other stage in progress is this stage's own pair tail, and its worker and verifier are gone | Go ahead. The tail stays as it is, and takes its turn when the head's verdict is settled, as in any pair |
| This stage is the tail of the recorded pair, and its head has landed | Go ahead |
| Any other stage in progress, or another pair's record | Refuse as today |

## Constraints

- A refusal is the message of a repair verb that would not start a fixer, or would not reassess a fixed candidate, inside the loop. This includes a fixer that a referee's brief asked for. Exit 75 and a dispatch gate are holds, not refusals.
- The message is stored as `fix_loop.refusal`: one line, local paths redacted by `redact_stage_paths` in `refusal` mode, and never empty. The closed loop keeps it. The `fix_loop_closed` event carries it as `refusal`, the tick log line for the close ends with it, and the escalation shows it.
- Stop reasons keep their names and order. `reassessment_refused` keeps its meaning.
- A stage with no open loop, a chat's `fix` or `reassess` included, is refused exactly as today.
- The predecessor check is untouched: a tail is still not repaired before its head lands.
- British English in prose, no em dashes, repo-relative paths only.

## Checks

- red: bash scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh
- green: bash scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh guards
- green: bash scripts/fix-loop-contract-smoke.sh
- green: bash scripts/referee-handoff-contract-smoke.sh
- green: bash scripts/pipeline-pair-smoke.sh
- green: bash scripts/reassessment-smoke.sh
- green: bash scripts/escalations-smoke.sh

## Acceptance criteria

The worker and the verifier run all seven Checks from the checkout root, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The loop waits, then runs (P-20261222-5dac).** `waits`: no fixer, no close, no counted failure and no escalation while the tail's worker lives; afterwards one round repairs the head, and head and tail land in order. `clock`: the wait ends at the tail's own wall clock.
2. **A returned tail does not refuse its head's repair, nor a landed head its tail's.** `returned` and `tail_loop`.
3. **A refusal is quoted (P-20261222-5dac).** `refused_fixer`, `refused_candidate`, `refused_brief` and `refused_path`: ledger, stage, log and escalation each give it, with no local path. `schema`: state and ledger validate, and both schemas describe the field.
4. **Guidance.** `docs` finds both passages. The verifier reads them against the table.
5. **The other refusals stand.** Check 2: another pair's integration, and a tail in progress when no loop is open.
6. **Nothing else moves.** Checks 3 to 7 are green. The verifier reads the diff and confirms that `loop_open` guards every relaxed refusal in `scripts/lib/reassessment.py`.
7. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base, and `git status --short` for uncommitted work, new files included. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/fix-loop-waits-for-pipeline-tail-contract-smoke.sh`
- **Assertions digest:** `sha256:7abcc2b9a4b7514a640642c47bdbd5602673b50b78963335f8a1272a559b39bc`
- **Oracle proof:** At `5994a536`, without cards 363 and 390, Check 1 exits 1. First failure, `waits: the loop did not wait for the tail's worker: fix-refused`, which is the event of 22 December. The other nine cases for new behaviour are red too. `guards` is a control and passes on the base. All eleven pass on a disposable stand-in, on the host (`both407.log`) and in the Codex workspace sandbox (`sb-standin407.log`). Twenty-two altered stand-ins each turned their named case red (`mut407.log`). Eighteen existing smokes on the loop, the pair, the referee, the repair guards and the escalation gave the same exit on the base and on the stand-in (`regbase407.log`, `reg407.log`). `ready-siblings-contract-smoke.sh` and `dependency-graph-smoke.sh` exit 1 on both and are not Checks. The logs are author scratch, not committed.
- **Residual risk:** The fixer and verifier are stand-ins, and the pair is written into the state rather than formed by a dispatch. A tail that has returned waits for all the head's rounds, which can be hours. Its verdict then rests on the usual rebase. A heartbeat kill of a waiting tail is not covered here.
- **Preparation receipt:** Harness card. Seats checked, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Running a head's fixer beside its tail's worker. Verifying the tail before its head. Refusals outside the loop's two repair verbs, which already log their reason. Any change to when a pair forms.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 75 minutes
- **Verifier wall-clock:** 75 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair, for a change across the loop, the repair guard and the escalation, with slow whole-fire tests. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Scope fails acceptance.

## Family-specific notes

Use Bash, Git, jq, yq and Python 3 with `jsonschema`. Check 1 takes about two minutes. Repositories and agents are disposable stand-ins. No network or live credentials.
