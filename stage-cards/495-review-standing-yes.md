# Stage card 495: A review chat may approve and queue routine fixes alone until 14 January 2027

## Metadata

- **Authored:** 2026-12-29
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.2 Sol <gpt-6-2-sol@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/495-review-standing-yes
- **Source:** Harness review, 29 December 2026. Operator: "yes to all as recommended, card the trigger and standing yes". Asked the same day whether the review chat should also queue the cards it approves, within existing caps: "Yes que this and let the review chat do that as well."
- **Proposal:** P-20261229-6bf5
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 494-review-due-notice
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** park
- **Scope:** skills/autometta-weekly-review/SKILL.md, docs/learning-log.md, scripts/review-standing-yes-contract-smoke.sh
- **Pairing rationale:** Bounded wording against a frozen test, with every limit settled below, for Sol 6.2 at medium effort. Opus 5.6 reads it for meaning from the other family.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 29 December 2026, read-only at the commit that made both tests executable; one finding, folded in: `landed` allows no later event, so the table and `record` now say what overruling a landed item needs. A second read of the queueing addition the same day raised one blocker and one gap, both folded in: who queues when a fresh chat prepares the cards, and that an overruled card stays queued behind the hold

## Surfacing concern

Since 15 December 2026 about 90 per cent of the non-policy proposals decided were approved, against half of the policy ones (`memory/proposals.jsonl`, read on 29 December 2026). Routine fixes waited a median of about 37 hours for that yes. The operator agreed to a trial: a review chat approves routine fixes alone and reports after. They allowed it once before, on 22 December: "Approve non-policy, report after (Recommended)". They then added queueing, because each batch would otherwise still wait for them before it could start.

This relaxes a rule that `docs/learning-log.md` calls deliberate, that a human approves every change to the harness. The limits below are the agreement, so the wording must not widen them.

## Objective

The review skill states what a review chat may approve and queue alone, until when, what stays with the operator and how it reports.

## Inputs (read these in your own context)

- `scripts/review-standing-yes-contract-smoke.sh` (frozen). Read it first.
- `skills/autometta-weekly-review/SKILL.md`, whole.
- `docs/learning-log.md`, "Why this shape".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `skills/autometta-weekly-review/SKILL.md`: one new section whose heading starts "Standing yes", between Procedure and "Running the approved cards overnight", that states every row of the table.
2. The same file, step 5: "Never approve on the operator's behalf" names the Standing yes section as its one exception. The sentence after it, on `policy` items, stays.
3. `docs/learning-log.md`, "Why this shape", the item on the human as composer: one or two sentences saying that the trial exists, that it ends on 14 January 2027, and where its limits are.

| Point | What the section says |
| --- | --- |
| Source | The operator agreed on 29 December 2026, P-20261229-6bf5 |
| Term | It ends at the end of 14 January 2027 UTC. The chat checks today's date first. Only the operator can renew it |
| Covers | Approving a non-policy proposal whose evidence the chat has opened and checked, and which shows a real cost or a recurrence |
| Limit | Up to eight cards a review |
| Queueing | The same chat may queue the cards for the proposals it approved this way, in an idle build clone, once each has passed `autometta-card-review`, and within the caps in force. Step 7 still has a fresh chat prepare them; that chat hands them back and the review chat queues them. It raises no cap, starts no drain and lifts no hold |
| Kept back | Any `policy` item. Any change to a gate, a cap, a frozen test or this section, whatever the item's kind. An open decision or a coverage exception on a card. The cutover to live `dev`. In doubt, ask |
| Who | A chat running this review. Not a chat attending a run under `yolo` |
| Note | The approval's `--note` cites the standing yes and P-20261229-6bf5, the evidence opened, and the cost or recurrence |
| Report | The review ends with a digest: each item approved with its evidence and cost, each card queued with its stage id and clone, and what was held. The operator may overrule any of them, recorded before it lands with `scripts/proposals.sh reject` and their words. If its card is queued, the chat first runs `autometta hold` on the clone, which stops new worker starts and leaves running work to finish, and tells the operator the stage is still queued and would start on a release. One that has landed needs a new proposal to revert it, since the ledger allows no event after `landed` |

## Constraints

- Add at most 35 lines to the skill and 5 to the document.
- Change no other rule in either file. Rejecting, dismissing and carding keep the rules they have.
- Do not say or imply that the trial covers anything the table does not name.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/review-standing-yes-contract-smoke.sh
- green: bash scripts/review-standing-yes-contract-smoke.sh kept
- red/green after 494-review-due-notice: bash scripts/review-due-notice-contract-smoke.sh guidance
- green: bash scripts/escalations-census-contract-smoke.sh
- green: bash scripts/run-design-batch-preparation-contract-smoke.sh
- green: bash scripts/orchestration-lessons-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1. The verifier also reads the section against each row of the table, since the cases find elements and not meaning.

1. **Term and grant (P-20261229-6bf5).** `term` and `grant`, read against the rows Source, Term, Covers and Limit.
   `queue`, read against Queueing. Reject wording that lets a chat queue a card for any other proposal on this authority.
2. **What the operator keeps.** `kept_back`, read against Kept back and Who. Reject wording that lets a chat approve an item in that row because its kind is `script`, `skill`, `template`, `schema` or `doc`.
3. **Record and report.** `record`, read against Note and Report.
4. **The two files agree.** `agrees` and `kept`. The verifier confirms from the diff that no other rule changed and that the line limits hold.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD -- . ':(exclude)state'` and `git status --short --untracked-files=all -- . ':(exclude)state'`. Only the files in Scope changed. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/review-standing-yes-contract-smoke.sh`
- **Assertions digest:** `sha256:341f2851f8fae3b85d53844b4dc69e9fb731136df8d169787f068eb26d316fc1`
- **Oracle proof:** At `5d1f90c4` Check 1 exits 1. First failure, `term: the review skill has no single section named Standing yes`. `grant`, `queue`, `kept_back`, `record` and `agrees` are red too, and `kept` passes there as the control. All seven pass on a disposable stand-in. Twenty altered stand-ins, each with one element removed, turned the named case red. Author scratch, not committed.
- **Residual risk:** The limits are guidance to a chat, not a gate in `scripts/proposals.sh`, which accepts any approval that carries a note. The digest and the ledger are what show a breach.
- **Preparation receipt:** Harness card. Base red, stand-in and altered stand-ins recorded. The other 230 smokes that name a file either card changes, or scan the scripts or skills, ran on one uncommitted stand-in of both cards: 228 exit 0. `dependency-graph-smoke.sh` and `superseded-status-smoke.sh` exit 1 with the same failures on the base, `jsonschema` being absent from the host `python3` among them. That run covers the neighbour-check notes, and those smokes are left out of Checks for that reason. `card-test` passes on the host and in the Codex sandbox. Usage recorded by the parent.

## Out of scope

A check in `scripts/proposals.sh`. Renewing or widening the trial. Letting a chat move live `dev`. `README.md` and `CLAUDE.md`, which describe the standing rule.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 30 minutes
- **Verifier wall-clock:** 30 minutes
- **Spend basis:** 1.5M cache-inclusive tokens per worker/verifier pair. 459-oracle-browser-evidence-and-refreeze, a comparable wording card, took 1.3M tokens. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Return the revision, the runner's result for each Check and the changed files. The verifier checks the frozen digest and reads the full diff. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

None. The test reads repository files. It needs no network, provider or process table.
