---
name: autometta-run-design
description: >-
  Design an Autometta run before anything is queued: decompose the work into
  stage cards, set pairings and gates, size the spend, and declare the
  parallelism plan. Use when the operator asks to "design a run", "plan the
  batch", "queue up a batch", or hands over a set of goals to turn into
  cards. This is the planning half; queueing and minding the live queue
  belong to add-stage.sh and the autometta-escalations skill.
---

# Designing a run

A run is designed once, before the first card is queued. Everything below is
decided here and written down (in the cards and in the queue order), so the
tick and the orchestration chat execute a plan rather than improvising one.

## 1. Decompose into cards

One observable outcome per card, in the shape of `templates/stage-card.md`.
Before writing a criterion, name the seat that will judge it and the command
that produces its evidence (lessons gotcha 16). Never let a smoke supply the
value it is testing.

Plan one frozen case per criterion and testable constraint. Record the base
red and digest, fill in `## Checks` with the expected outcome of each command,
and run strict lint. Commit the card and oracle, then run
`autometta card-test REPO CARD`. Review its advisory receipt before queueing.
Allow for one independent cross-family cold read by default and record any
authorised pairing exception. A larger test, reference implementation, code
map or conventions survey needs a named risk on the card first.

**Instrumentation and alarm cards dispatch first.** The 2026-08-25 run
queued the outlier alarm behind the heavy refactor it should have been
watching, and a 76.5M-token dispatch ran unremarked (run-lessons entry 18).
If a card in the batch improves the loop's own visibility, it goes ahead of
every card it would have observed.

## 2. Pairing

Cross-family per stage: worker in one family, verifier in the other, per the
load-bearing belief. Additionally, **alternate the worker family across
adjacent stages**. With cross-family verification, alternation puts a stage's
worker on the same provider as the previous stage's verifier, so the pipeline
overlap class (section 4) draws on that provider twice. The ordinary
provider-window quota gate holds such an overlap where headroom is thin.

Route the open-ended brief to the stronger tier and the mechanical sweep to
the cheaper one; record the reasoning in the card's pairing rationale.

**Effort tops out at `high` unless the operator asks for more.** Set
`xhigh` or `max` only when the operator has asked for it on this card, and
quote the request on a `- **Effort approved:**` metadata line;
`card-lint --strict` refuses xhigh or max without one. Default worker effort is `high`
for a fresh design or an open-ended brief, `medium` for a re-brief or
narrow fix, and `low` or omitted for a mechanical sweep. Verifiers default
to `high`. Effort multiplies thinking tokens on every turn of a long run,
and it does not buy consistency: explainer-batch's design card 16 failed
three times at Fable xhigh on narrow contradictions the cross-family
verifier caught. A card that failed for lack of reasoning depth, not for
inconsistency, is the case to raise effort, and only with the operator's
yes.

Pin Sol verification to `gpt-6.1-sol`. Sol 6.2 remains available as a
worker. The operator reported extra acceptance tests in Sol 6.2 verdicts.
Review verification when Sol 6.3 is available. Keep the pin until the
operator changes it.

When you choose Astra for a new worker, verifier, fixer or referee, use
`gpt-6.3-astra` unless the operator specifies another release. Resolve the
identity with `agent-whoami --model gpt-6.3-astra` even when starting from
an earlier card. Keep existing explicit pins until the operator re-briefs
them. This does not change the choice of tier or the Sol and Luna defaults.

**Place Fable and Astra by role, not by price.** They are the right worker
for high-complexity work and UI work, where they land in fewer attempts
and so cost fewer tokens overall; choose them there without hesitation. They
cost most in a role that does not need them, above all as verifier:
checking criteria is a reading task, and a cheaper cross-family verifier
gets there sooner. `card-lint` prints a `frontier-tier` NOTE (never an
error) for either pin; answer it in the pairing rationale by saying why the
role needs the tier.

## 3. Gates

Draw the dependency DAG before ordering the list. Any stage that reads what
another stage writes names it on a `- **Depends on:**` line; a legacy
`- **Gate:** stage-completed:` line is refused on a card that also has
`Depends on`. A card with neither omits both lines (`Gate: none` is refused at
queue time).
Queue order alone gives no ordering guarantee, so declare `Depends on` when
one card must follow another.
Cleanup and migration cards that need a quiet tree gate on `queue-empty`.

## 4. The parallelism plan

Declared here, per adjacent pair of stages, and only ever these classes:

- **`serial`** (declared with `- **Dispatch:** serial`; there is no
  default, `add-stage.sh` refuses a card that carries neither this line nor
  `Path claims`): worker N+1 normally dispatches after stage N lands.
  A later card can start first while an earlier card is held by quota.
  Correct whenever the pair shares files, either stage touches `tick.sh` or
  `scripts/lib/`, or either card's scope is open-ended.
- **`pipeline`**: worker N+1 may dispatch while verifier N is still
  running. Permitted only when ALL of:
  1. Both cards carry **path claims** (the paths the stage may modify) and
     the claims are disjoint.
  2. Worker families alternate across the pair (section 2). The tail worker
     can then share the head verifier's provider, and the ordinary quota gate
     holds the overlap when that provider's headroom is thin.
  3. Remaining budget headroom covers two large dispatches (p95 of
     `state/cost-log.jsonl` for this repo, not the median), because the cap
     bounds new work, not spend.

Landing policy for a `pipeline` pair, written into both cards. It holds for
every pair, ready siblings and claims-only pairs alike, and at every place a
base can move: the tick's fast-forward, `phat-controller.sh merge-awaiting`
and the deprecated commit in the subscriber checkout.

- Head first: N lands before N+1, always. From the moment the pair forms N+1
  carries an order link to N, and while it stands N+1 is held whenever N is
  pending, in progress, or passed and still awaiting integration.
- If N **fails** (a verifier FAIL, a stall, a dead agent, any end that is not
  a PASS), the link is dropped and N+1 lands by plain fast-forward. Requeueing
  N afterwards does not hold N+1 again.
- If N **passes and lands**, N+1 is rebased onto the new base before its
  verifier **only if the two diffs are file-disjoint** (a mechanical rebase,
  no judgement), and the link is dropped once it sits on N's landed commit.
  A shared file, at any hunk, or a rebase conflict stalls N+1 for an
  escalation; headless conflict resolution stays on the forbidden list.
- If N **passes but awaits integration**, N+1 is verified on its own base and
  its PASS is recorded as awaiting. `merge-awaiting` lands N once its conflict
  clears, then N+1 after the same file check, with no second verification. If
  N+1 changed a file N changed, it stays awaiting and the output names the
  file.
- A renamed file counts as both its old and its new name, so N+1 editing a
  file N renamed is a shared file.
- A comparison that cannot be computed holds N+1, and so does a head that
  records no dispatch base tip. It is never read as disjoint.
- N+1 dispatched again outside the pair, for example after a requeue, lands on
  its own PASS.
- A FAIL in an overlapped pair drops only that pair to `serial`, and the next
  eligible pair may overlap again (card 113).
- A pair is two cards. A tail does not head the next pair.

**Ready siblings.** Plan the queue with a shared prerequisite first, then
its siblings in adjacent queue positions. Siblings that touch disjoint files
declare the same `Depends on` set, exactly one `- **Dispatch:** pipeline` line
and `Path claims`; queue them up front and each stays pending until the
prerequisite has landed on the base. The pair then forms only on a proven
common base: the head records its dispatch base tip and the base still sits
at it, before the tail's worktree is cut and again after. If the base has
moved, the tail simply runs serially. Admission refuses a dependency card with
claims and no Dispatch line, claims with `Dispatch: serial`,
`Dispatch: pipeline` without claims, a Gate line, a value other than exactly
`serial` or `pipeline`, and any card with two or more Dispatch lines, counted
anywhere in the card, fenced blocks included. Siblings that share a file, a
parent and child, and a root with a serial dependent stay `serial`. Spend plan:
only the head's verifier and the tail's worker overlap. With two alternating
worker families and cross-family verification, the tail worker can sit on the
head verifier's provider, and the provider-window reserve gate holds that
overlap where headroom is thin. Provider settings do not change.

When a card re-pins a regression by changing an existing frozen test's
expected result, include every card that runs that regression in the batch
dependency check. Each of those cards declares `Depends on` for the card
that re-pinned it.

**Mechanical status.** The bounded pipeline mechanism exists. Queue insertion
parses each card's `Path claims:` line, and the tick may overlap worker N+1
with verifier N only after checking claims, alternating families and two-p95
budget headroom. Landing is head first for every pair and actual-diff
checked, in the tick and in `merge-awaiting`; a failure drops only the affected
pair to serial and releases its tail. A card without claims must declare
`Dispatch: serial` itself; queue insertion refuses one that declares neither. Cross-repo parallelism remains
independent: two subscribers with fed queues can run concurrently under one
drain.

## 5. Spend plan

Size preparation by tier during the
[preparation trial](../autometta-card-review/SKILL.md#preparation-trial).
An ordinary card need only allow for the preparation steps it will run.

Estimate the batch from `state/cost-log.jsonl` (median per role, and the
p95 for the headroom rule). `autometta cost-tolerance show <repo>` prints the
caps in force and their sources beside the selected profile; it is read-only
and no gate enforces the profile yet, so plan against the caps. If the operator authorises a drain, size its
total cap to cover recorded window spend plus the estimate and one outlier,
and set its expiry **inside** the current UTC window: a drain that
spans the boundary converts the self-healing daily reset into a 24-hour
halt (run-lessons entry, 2026-08-25 morning). A re-brief is not a discount;
budget attempt 2 at attempt 1's scale unless the re-brief only corrects
details on a preserved tree.

Record preparation separately from worker/verifier estimates, including cache
reads, reference experiments and review sessions. The preparation meter
measures without a cap. Record actual usage with the admission receipt in
`autometta-card-review`. Prefer the smallest
useful preflight that makes one bounded attempt actionable. Preserve independent
verification and final acceptance instead of paying for a full implementation
in a preparation session. Explain material differences between dashboard
predictions and historical estimates before using them for the cost comparison.

Before queue review, run
`scripts/readiness-headroom.sh REPO CARD BATCH RETRY WORK_TICKS`
for each card against the same batch, retry and work tick estimates. CARD
estimates one worker/verifier attempt. BATCH includes CARD and all planned
first attempts. RETRY is additional estimated retry demand on top of BATCH.
Use nonnegative integer tokens with the same accounting basis as recorded
window spend in `state/budget.json`. Estimates and retry allowance are planning
inputs; recorded spend is observed usage, not another estimate.

Estimate `WORK_TICKS` separately from tokens. Count each expected work tick
left to run in the current UTC day, including dispatch, in-flight supervision
and planned repairs. Exclude idle polls. There is no fixed charge per stage.
Five planned work ticks plus two for repairs give `WORK_TICKS=7`.

Report the effective token cap, recorded spend, remaining headroom and card,
batch and batch-plus-retry token shortfalls to the operator before queue review.
Include the work tick forecast, with projected remaining ticks or the shortfall
and the reset time (`reset_at`, the next UTC midnight). For an earlier
recorded window, only the tick forecast starts from zero used. The token
figures still use recorded spend. The forecast is advisory and grants no
dispatch authority.

The helper resolves an active scoped drain, repo cap, host default and floor
in that order, without changing any of them, even for an expired drain.
Unknown spend or invalid inputs exit nonzero and leave readiness unresolved.
A valid shortfall exits zero. If the plan requires more headroom, reduce it or
seek operator authorisation for a cap change or drain.

Worked example: with a 650,000-token cap and 100,000 recorded tokens spent,
`scripts/readiness-headroom.sh REPO 700000 900000 400000 7` compares a 700,000
card estimate, a 900,000 batch estimate including that card and a 400,000 retry
allowance against 550,000 headroom. Report shortfalls of 150,000 for the card,
350,000 for the batch and 750,000 for the batch plus retries before queue review.
The report leaves the cap and recorded spend untouched.

## Recovery planning

Default to ten total worker attempts per stage, recorded as
`Recovery attempts: 10`; honour explicit operator overrides. Estimate one
attempt separately from retry headroom: the allowance is not a promise that
all ten fit, and existing budgets remain binding. The escalation chat
diagnoses and repairs each failure through the standard recovery policy;
no automatic blind rerun or new model polling loop is created.

Spend sizing counts the fix loop. A card's `Fix rounds` (defaulting to the
attempts left after counting the current worker attempt) and
`Loop allowance` (default three times the leading figure in its `Spend basis`)
bound its worst case beyond the first attempt, and `Amendment authority`
(default `decide-and-flag`) decides whether a referee may change a frozen test
alone. A batch estimate states which defaults it assumed, and a card that
needs a tighter bound sets the lines explicitly.

## 6. Hand over

**Before enqueue,** run `scripts/wakeups.sh status` as a read-only check.
In the raw `owners` records, select the entry keyed by the resolved subscriber
path. Compare its `family` and exact session ID (`session`) with the intended
chat or agreed delegate. Check the lease and pending wakes (`pending`), noting
any batch ID and status and the current `last_received` for comparison at
handoff. A registration is live only when `closed` is false and `expires_at`
is strictly later than the observation time in epoch seconds. Report a missing,
closed or expired registration as a coverage gap and leave attendance unverified.

**On mismatch,** report the expected and observed families and sessions, lease
and any pending delivery. Preserve intentional delegation when the operator's
run instruction or a recorded handoff names the delegate, repo, family and exact
session ID. Verify that exact session. Without that evidence, report a mismatch.
Leave the current owner in place and leave reconciliation of any outstanding
wake to that owner or the operator. Park replacement until pending delivery is
resolved and there is an explicit operator-authorised handoff. Follow `yolo`
when unattended and leave a live owner in place. These checks are read-only.

Queue the cards with `add-stage.sh` in gate order, confirm the ticker's
NEXT section (or the run's card list in Cat Herdr's Runs view, where it is
installed) shows the intended order, and hand the queue to the tick and
the operator's escalation chat. The design session's remaining job is feedback, re-briefs
and landing-boundary commits, not driving dispatches by hand.

**At handoff,** rerun `scripts/wakeups.sh status` and repeat the same comparison
and mismatch handling for the resolved subscriber path. Report registration,
native wake receipt and worker pickup separately. Confirm receipt only from a
new `last_received` on the intended session (or agreed delegate) with the relevant
batch ID (`id`) and receipt time (`at`). An old receipt and empty `pending` leave
delivery unverified. A Stop can clear `pending` without updating `last_received`,
so an empty field proves neither receipt nor a missed wake. Confirm worker pickup
from a current `worker_started` lifecycle event matching the repo, `run_id` and
stage. Match `agent_id` to the worker registration and check `created_at`
against the current attempt's start time. Without that match, report pickup as
unverified. Queue insertion or a run start alone is insufficient.

Where the harness got in the way of the design (a gate it cannot express, a
spend basis the caps cannot hold, a pairing a script refuses), record it with
`autometta-learning-log` before handing over.
