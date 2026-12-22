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
- **Cold read:** pending, parent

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

1. `scripts/phat-controller.sh`: `accept <repo> <stage-id> --waive IDS --note TEXT`, with comma-separated criterion ids. It runs under the repo lock, journals its decision and outcome, and asks for a fleet tick after a success. A blank note is bad usage, exit 2. Any unmet condition below exits 3 with a reason and changes nothing except the journal. On success:
   - the base branch gains one merge commit whose parents are the old tip and the preserved commit, even where a fast-forward is possible. The same commit appends a `## Recovery log` section to the card with the waived ids, the candidate and the note, and carries an `Autometta-Operator-Waived: IDS` trailer. If the commit or the state write fails, the base and the card go back to where they were;
   - the stage reads `completed` with `completed_at`, `commit` set to the merge, and an `integration` record: `merged`, the preserved commit as `head`, and `operator_accepted` with `waived_criteria` (strings), `note` and `accepted_at`;
   - the run worktree, the run branch and the caller's repair claim are removed. The FAIL report, the `wip/` ref, the budget and the failure count stay as they are.
2. `schemas/state.yaml.json`: `integration.operator_accepted` with those three required fields.
3. `scripts/phat-controller.sh`: `role-routes <card> [--only codex|claude]`. It prints one tab-separated line each for worker, verifier, fixer and referee, in that order: role, identity, family, and `card` or `default`. The referee comes from the same code that dispatches one. `--only` exits 3 and names each role outside that provider. A referee that dispatch would refuse also exits 3.
4. `scripts/phat-controller.sh`: `- **Referee:** none` is the supported way to keep a referee out. `role-routes` prints `none` for its identity and family. A dispatch refuses before any gate or round, with a reason containing `Referee: none`, and the case parks.
5. `skills/autometta-escalations/SKILL.md`: a row in the recovery route table for `accept`, and in the "A referee park" item the `approve-amendment` verb from card 365 followed by `reassess`. Both need the operator's explicit yes in `--note`. The `accept` row says a standing authority is not enough.
6. `skills/autometta-escalations/SKILL.md`: one paragraph for a chat whose run a fleet watcher attends. Do not open a question dialog, because it stops your wakes. Append the question and your recommendation to the pending escalation file and stay free. Take an action already inside the brief's ceilings without asking. Anything outside them still waits for the operator's yes.

### Conditions for an acceptance

| Subject | Condition |
| --- | --- |
| Criteria | `--waive` names exactly the criteria the bound report marks FAIL or NOT JUDGED, in any order. Omitting one, or naming one that passed or is not in the report, is refused |
| Stage | `verifier_failed`, no open fix loop, no live role, no other chat's claim, not on a stacked snapshot, and no landing-order hold |
| Report | Present, and the one the stage's completion receipt names if it has a receipt |
| Candidate | The preserved commit exists and is not yet in the base. A run worktree, if present, matches it and is clean |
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

1. **A waiver lands the candidate (P-20261210-2eed).** `land` and `unmoved` give the merge, card entry, trailer, stage record and cleanup of Deliverable 1, validate against the schema and release a dependent stage. `refuse` refuses each unmet condition, and `hook` a failed commit, with nothing changed.
2. **Every role's provider is visible (P-20261201-3365).** `routes` matches the referee that dispatch then starts, and `--only` names the roles outside it. `parked` shows `Referee: none` passing `--only codex` and parking a dispatch.
3. **Guidance.** `guidance` finds both verbs where Deliverable 5 puts them.
4. **A watched chat stays free (P-20261218-30e5).** `attended` finds the paragraph of Deliverable 6. The verifier reads it and rejects wording that lets the chat act outside the ceilings.
5. **Existing behaviour.** Checks 2, 3 and 4 stay green.
6. **Scope.** The verifier runs `git diff --name-only <dispatch-base-sha> HEAD` with the recorded dispatch base and checks that only Scope paths changed and that a failed state write puts the base back. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/operator-accept-and-role-routes-contract-smoke.sh`
- **Assertions digest:** `sha256:f32c292b978195b30c14aa077118999f4427624a20351a6859269987b124d086`
- **Oracle proof:** At `bd5202ad`, Check 1 exits 1. First failure, `land: accept exited 2 on a failed stage whose open criteria were waived`: the verb does not exist. `unmoved`, `refuse` and `hook` fail on the same missing verb, `routes` and `parked` on the missing `role-routes`, `guidance` on the missing table row and `attended` on the missing paragraph. All eight cases pass on a disposable stand-in built on card 365's. Thirty-two altered stand-ins each turned their named case red. In `refuse`, `verdict` and `gone` stayed green with one rule removed and were not isolated.
- **Residual risk:** The verb records what the chat says the operator said. It cannot prove that the operator said it. A failed state write is a diff check. The fixture comes from Git history at `bd5202ad` and stubs the agents.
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
