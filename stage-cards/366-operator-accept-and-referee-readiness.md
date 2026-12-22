# Stage card 366: Give the operator an accept verb and a view of every role's provider

## Metadata

- **Authored:** 2026-12-22
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/366-operator-accept-and-referee-readiness
- **Source:** Weekly review, 22 December 2026.
- **Proposal:** P-20261210-2eed
- **Also closes:** P-20261201-3365, P-20261218-30e5
- **Capabilities:** orchestration
- **Depends on:** 365-approved-parked-amendment-is-reverified
- **Dispatch:** serial
- **Scope:** scripts/phat-controller.sh, schemas/state.yaml.json, skills/autometta-escalations/SKILL.md, scripts/operator-accept-and-role-routes-contract-smoke.sh
- **Worker effort:** high
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Pairing rationale:** Sol 6.2 for two controller verbs with a fixed contract. Opus 5.6 independently checks that a waiver cannot land more than the operator named.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 22 December 2026, read-only at 8f7d9fd; findings folded in: the `Referee: none` exemption, clean-up failure, an existing Recovery log, the order check without a run branch, zero schema errors, schema descriptions, and refusals that name their reason, and a failed state write.

## Surfacing concern

Two gaps in what `scripts/phat-controller.sh` lets an operator do, and one in what the escalations skill tells a chat:

- **Accept (P-20261210-2eed).** An operator who accepts a stage despite its FAIL has no route. On emergence-viewer 86 the chat merged the wip branch by hand and edited `state/state.yaml` to `completed`, outside the tick lock. It recurred on contract-crawler 51, where the FAIL was a process breach no fixer can cure.
- **Referee readiness (P-20261201-3365).** A Codex-only batch passed its pairing checks while its default referee was still Claude. Nothing shows the referee a card would get before one is dispatched. `Referee: none` already stops the dispatch, but only by accident, with the reason `referee must be in the other family`.
- **Question dialogs (P-20261218-30e5).** On 18 December two repo chats, market-emergence and aegis, opened question dialogs in detached panes. A chat in a dialog takes no wakes and the fleet watcher may not answer for the operator, so both runs stood idle for about 70 minutes. One question was already inside the agreed ceilings. Card 367 shows the watcher such a chat. Nothing tells the chat not to do it.

## Objective

The operator can land a failed candidate under a recorded waiver, and can see every provider a card would use before it runs. A chat under a fleet watcher stays free to take wakes.

## Inputs (read these in your own context)

- `scripts/operator-accept-and-role-routes-contract-smoke.sh` (frozen). Read it first.
- `scripts/phat-controller.sh`: `pc_referee_dispatch`, `pc_reassessment_locked`, `pc_card_append_text`, `pc_merge_awaiting_candidate`, `pc_main`.
- `scripts/tick.sh`: `integration_record`, `pipeline_tail_landing_hold_reason`, `stacked_refuse_snapshot`, `reassessment_tree_matches`, `teardown_run_worktree`, to read only.
- `schemas/state.yaml.json`: `integration`.
- `skills/autometta-escalations/SKILL.md`.

## Deliverables

1. `scripts/phat-controller.sh`: `accept <repo> <stage-id> --waive IDS --note TEXT`, with comma-separated criterion ids. It runs under the repo lock, journals its decision and outcome, and asks for a fleet tick after a success. A blank note is bad usage, exit 2. Any unmet condition below exits 3 with a reason and changes nothing except the journal: the state file, report, card, budget gates, refs, checkout, run worktree, repair claims and tick requests stay as they were and no agent starts. On success:
   - the base branch gains one merge commit whose parents are the old tip and the preserved commit, even where a fast-forward is possible. The same commit adds one entry to the card's Recovery log with the time, the waived ids, the candidate and the note, and carries an `Autometta-Operator-Waived: IDS` trailer. If the commit or the state write fails, the base and the card go back to where they were;
   - the stage reads `completed` with `completed_at`, `commit` set to the merge, and an `integration` record: `merged`, the preserved commit as `head`, and `operator_accepted` with `waived_criteria` (strings), `note` and `accepted_at`;
   - the run worktree, the run branch and the caller's repair claim are removed. If any of them cannot be, the landing stands: print the merge as usual, name each leftover on stderr and in the journal's `acted` outcome, still ask for the fleet tick, and exit 1. The FAIL report, the `wip/` ref, the budget and the failure count stay as they are.
   The entry goes at the end of the card's last `## Recovery log` section, before any section that follows it. Only a card without one gains the heading, at its end. No other text changes.
2. `schemas/state.yaml.json`: `integration.operator_accepted` with those three required fields, no others, at least one criterion id and a non-empty note. Update two descriptions: `integration` is also written for a FAIL the operator accepted, and `merged` is a merge commit for such a stage, not a fast-forward.
3. `scripts/phat-controller.sh`: `role-routes <card> [--only codex|claude]`. It prints one tab-separated line each for worker, verifier, fixer and referee, in that order: role, identity, family, and `card` or `default`. The referee comes from the same code that dispatches one. `--only` exits 3 and names each role outside that provider. A referee that dispatch would refuse also exits 3. `Referee: none` is the one exception: it is a choice, not a fault, so it exits 0 and `--only` skips it.
4. `scripts/phat-controller.sh`: `- **Referee:** none` is the supported way to keep a referee out. `role-routes` prints `none` for its identity and family. A dispatch refuses before any gate or round, with a reason containing `Referee: none`, and the case parks.
5. `skills/autometta-escalations/SKILL.md`: a row in the recovery route table for `accept`, and in the "A referee park" item the `approve-amendment` verb from card 365 followed by `reassess`. Both need the operator's explicit yes. Both say to quote their words and the time in `--note`, and that a chat under `yolo` never runs the verb. The `accept` row also says a standing authority is not enough.
6. `skills/autometta-escalations/SKILL.md`: one paragraph for a chat whose run a fleet watcher attends. Do not open a question dialog, because it stops your wakes. Append the question and your recommendation to the pending escalation file and stay free. Take an action already inside the brief's ceilings without asking. Anything outside them still waits for the operator's yes.

### Conditions for an acceptance

| Subject | Condition |
| --- | --- |
| Criteria | `--waive` names exactly the criteria the bound report marks FAIL or NOT JUDGED, in any order. Omitting one, or naming one that passed or is not in the report, is refused |
| Stage | `verifier_failed`, no open fix loop, no live role, no other chat's claim, not on a stacked snapshot, and no landing-order hold (below) |
| Report | Present, else refused with `no FAIL report`, and the one the stage's completion receipt names if it has a receipt |
| Candidate | The preserved commit exists, else refused with `no preserved commit`, and is not yet in the base. A run worktree, if present, is on that commit and clean |
| Landing order | The hold compares what the preserved commit changed, whether or not the run branch still exists. `pipeline_tail_landing_hold_reason` takes a branch name and holds on one that does not resolve, so give it the run branch or the `wip/` branch, whichever points at the commit |
| Checkout | On the stage's base branch and clean outside `state` |
| Merge | No conflict. A conflict is refused, never resolved |

## Constraints

- The verdict is never rewritten and an acceptance is never recorded as a PASS.
- `accept` clears no halt, pause or failure count and starts no agent.
- Default referees and the referee's own rules are unchanged.
- No change to `scripts/tick.sh` or any other frozen test.

## Checks

- red: bash scripts/operator-accept-and-role-routes-contract-smoke.sh
- green: bash scripts/referee-contract-smoke.sh
- green: bash scripts/reassessment-smoke.sh
- red/green after 365-approved-parked-amendment-is-reverified: bash scripts/approved-parked-amendment-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run all four Checks from the checkout root. Named cases belong to Check 1.

1. **A waiver lands the candidate (P-20261210-2eed).** `land` and `unmoved` give the merge, card entry, trailer, stage record, clean-up and tick request of Deliverable 1 and release a dependent stage. `log` uses a card that already has a Recovery log, and `branchless` a stage with only its preserved commit, behind a landed head. `leftover` keeps the landing when clean-up fails. `refuse` has one case for each unmet condition, `hook` a failed commit and `unsaved` a failed state write, with everything Deliverable 1 lists unchanged.
2. **Every role's provider is visible (P-20261201-3365).** `routes` matches the referee that dispatch then starts, and `--only` names the roles outside it. `parked` shows `Referee: none` passing `--only codex` and parking a dispatch.
3. **Schema and guidance.** The state file has no schema error before or after an acceptance, and seven malformed `operator_accepted` values are refused (`land`). `schema` finds both descriptions updated. `guidance` finds both verbs where Deliverable 5 puts them, attended only.
4. **A watched chat stays free (P-20261218-30e5).** `attended` finds the paragraph of Deliverable 6. The verifier reads it and rejects wording that lets the chat act outside the ceilings.
5. **Existing behaviour.** Checks 2, 3 and 4 stay green.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base and checks that only Scope paths changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/operator-accept-and-role-routes-contract-smoke.sh`
- **Assertions digest:** `sha256:4a240cb356d1b747ce46ad47dc0e153fde2cc1fe84a00b9561fb3158123a197c`
- **Oracle proof:** At `6d9fa90d`, Check 1 exits 1. First failure, `land: accept exited 2 on a failed stage whose open criteria were waived`: the verb does not exist. `unmoved`, `log`, `branchless`, `leftover`, `refuse`, `hook` and `unsaved` fail on the same missing verb, `routes` and `parked` on the missing `role-routes`, `guidance` on the missing table row, `attended` on the missing paragraph and `schema` on the old descriptions. All thirteen cases pass on a disposable stand-in built on card 365's. Fifty-two altered stand-ins each turned their named case red, with at least one for every condition in the table.
- **Residual risk:** The verb records what the chat says the operator said. It cannot prove that the operator said it. The fixture comes from Git history at `bd5202ad` and stubs the agents.
- **Preparation receipt:** Harness card. Seats checked, claims closed over the integration record's readers and the referee route, base red and stand-in green recorded, existing smokes compared between base and stand-in. Usage recorded by the parent.

## Out of scope

Acknowledging the escalation, which stays with the chat, accepting a stalled stage, resolving a conflict, a run-wide provider setting, and the run-design skill, card template and docs, which cards 374, 375, 361 and 363 own.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 6M cache-inclusive tokens per worker/verifier pair, in line with card 348 on the same script. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered test fails acceptance.

## Family-specific notes

Use Bash, Git with history, jq, yq and Python 3 with jsonschema and yaml. Subscribers, homes and agents are disposable stubs. No network or live credentials.

## Recovery log

- Fixer round 1, dispatched 2026-12-22T22:41:44Z on base d6661031d511af6e83c7ab48662b8c7fffc7b56d. Fixed from addac328c6806afdb6898643811200f17477d4be (wip/366-operator-accept-and-referee-readiness-attempt-1) in 49edb1fb92c0522ddf1f540e779f8e4bbff67bd3. The waiver treated the report as a unique list restricted to PASS, FAIL and NOT JUDGED instead of a set of IDs open if any row fails or is not judged. Panel aggregation preserves repeated rows, and OPERATOR rows are supported by verifier intake. Reused reassessment.py operator-criteria and the tick's declared-operator predicate; only valid Metadata declarations exempt OPERATOR rows. Undeclared OPERATOR rows require waiver. Deduplicated the open ID set while retaining duplicate/extra waiver refusal. rg confirmed pc_accept_criteria has only the pc_accept caller, through pc_main accept and bin/autometta phat-controller; both probes exercise the public CLI. The tick and reassessment already distinguish declared OPERATOR rows.. Evidence in state/uat/366-operator-accept-and-referee-readiness/fix/1/evidence.md.
