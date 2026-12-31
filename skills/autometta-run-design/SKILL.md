---
name: autometta-run-design
description: >-
  Design an Autometta run before anything is queued: decompose the work into
  stage cards, set pairings and gates, size the spend, and declare the
  parallelism plan. Use for batch carding when the operator says "card these
  up", "design a run", "plan the batch", "queue up a batch" or supplies
  several goals to turn into cards. Use subagents for independent drafts
  where practical. Queueing and attendance belong to add-stage.sh and the
  autometta-escalations skill.
---

# Designing a run

A run is designed once, before the first card is queued. Everything below is
decided here and written down (in the cards and in the queue order), so the
tick and the orchestration chat execute a plan rather than improvising one.

## 1. Decompose into cards

[Choose the route first](../autometta-card-review/SKILL.md#choose-the-route-first)
for each change before planning lanes. Leave changes that are quicker in
chat out of the batch and tell the operator the expected preparation time
for the remaining changes.

### Draft independent cards in parallel

For a batch, use subagents by default when two or more drafts can proceed
independently and the time saved justifies coordination. A single small card
usually stays with the parent. If delegation is unavailable, needs explicit
permission or would exceed the agreed budget, do the work locally. Respect
any request for serial preparation.

Prepare a batch in a fresh chat from a written handover and keep the parent
chat short.

Until 14 January 2027,
[Lighter preparation](../autometta-card-review/SKILL.md#lighter-preparation-on-trial-to-14-january-2027)
applies wherever the steps below ask for more. Authors draft in parallel
and prove in series, at most two cards in proof at once, and the batch
cites the last merged sweep for its base in place of a fresh baseline.

1. The parent checks existing work, settles shared decisions and maps card
   IDs, dependencies, file ownership and any frozen cases moving between
   cards. Keep coupled drafts with one author. Two cards can be drafted
   together even if their implementations must run in sequence.
2. Show the assignments, including each author's model and effort. Start a
   small first wave of Codex or Claude Code subagents within the host limits.
   Give each author a distinct worktree at the same committed base. Preview
   `bash "$autometta_root/scripts/card-lanes.sh" REPO PARENT BATCH LANE...`
   using the root from `autometta --version` and an existing parent directory
   outside the checkouts. Keep each lane worktree beside the repo, never in
   session scratch or a temporary folder. Insert `--create` before REPO to
   create the lanes. Check the returned base and paths. Uncommitted edits
   stay in the original checkout.
3. Assign each author the outcome, constraints, judging seat, owned card and
   test paths, and spend allowance. Use `autometta-card-review` and
   `autometta-oracle` for the draft, focused test, red proof and strict lint.
   Commit each card and its test as soon as each is written.
   Return commits, checks, gaps and preparation usage. Drafting gives no
   authority to implement, amend existing frozen tests, queue or dispatch.

   After each drafting round, back up the lane branches to the private remote
   under their own names using the route in `docs/setup.md`. Push only when
   `git-push-check` prints `PUSH` and, on `ASK` or `HOLD`, report the verdict
   without pushing.
4. While authors draft, the parent runs the common baseline once using
   `scripts/batch-baseline.sh REPO`. Review
   the combined changes for missing coverage and conflicting claims. Obtain
   the required independent cold reads and resolve findings.

   Before admission, merge the cards' scratch stand-ins in queue order onto
   a disposable copy of the cards tip and run every card's Checks there one
   at a time. Resolve conflicts between stand-ins by hand. Where a later card
   replaces an expectation by an authorised amendment, run the amended test
   in place of the old one and list the amendment, and treat any other red
   Check as a coupling to fix in the cards.

   Admit no card until every contract it amends and the repo's unit suite,
   where there is one, have run on the merged stand-ins. Compiling a contract
   or applying its patch does not count as a run. Record each command and
   result on the card. Only an authorised coverage exception lifts this rule.

   Take timing figures in a quiet, serial pass after the drafts and cold
   reads have finished.

   Repeat strict lint and `autometta card-test` on the final admission commit for every
   card. Include every author and reviewer in the preparation receipt.
   The parent owns integration and any authorised queue insertion.

Choose runtime dispatch separately under section 4. Parallel drafting alone
does not establish that two workers can safely overlap.

### Card scope

One observable outcome per card, in the shape of `templates/stage-card.md`.
Before writing a criterion, name the seat that will judge it and the command
that produces its evidence (lessons gotcha 16). Never let a smoke supply the
value it is testing.

A run worktree starts with the tracked files, the shared `state/` link and,
where the subscriber has a `node_modules`, a link to it or a private copy
when the card declares `Worktree dependencies: local-copy`
(`ensure_run_worktree` in `scripts/tick.sh`). Nothing else gitignored is
present. For any private or gitignored input or local interpreter the card
needs, prove from a fresh worktree of the base that each seat can reach it
before queueing.

Plan one frozen case per criterion and testable constraint. Record the base
red and digest, fill in `## Checks` with the expected outcome of each command,
and run strict lint. Commit the card and oracle, then run
`autometta card-test REPO CARD`. Review its advisory receipt before queueing.
Allow for one independent cross-family cold read by default and record any
authorised pairing exception. A larger test, reference implementation, code
map or conventions survey needs a named risk on the card first.

In each card's `Dispatch envelope`, tell the worker and the verifier to run
its Checks with `autometta run-checks --out FILE CARD` and repeat the same
call while it exits 3. Use the copy of CARD inside the run worktree. Use
`scripts/run-checks.sh --out FILE CARD` only as a fallback in a checkout that
holds the script, such as this repo, or where the installed launcher lacks the
verb. The command runs the Checks one at a time. Put FILE in the verifier's
evidence directory or the worker's temporary directory, never among the
deliverables.

**Instrumentation and alarm cards dispatch first.** The 2026-08-25 run
queued the outlier alarm behind the heavy refactor it should have been
watching, and a 76.5M-token dispatch ran unremarked (run-lessons entry 18).
If a card in the batch improves the loop's own visibility, it goes ahead of
every card it would have observed.

## 2. Pairing

Keep each stage cross-family, with the worker in one family and the verifier
in the other. For pipeline planning (section 4), use the effective
`pipeline.pair_on` setting. A non-empty `AUTOMETTA_PIPELINE_PAIR_ON` takes
precedence over `.autometta.local.yaml`. `family` is the default and the
fallback for an invalid value. It requires different worker families.
`target` adds the model ID for local workers and compares cloud workers by
family. `off` skips only worker alternation. Two Sol workers fail `family` and
can qualify under an already configured `off` if the remaining gates pass.

For either overlap, plan provider pressure from the roles that actually run
together, the head verifier and the tail worker. With alternating cloud
workers and cross-family verification, those roles can share a provider
window. The ordinary quota gate still applies. Stacked dispatch has its own
admission rules and is independent of `pipeline.pair_on` and pipeline claims.

Route the open-ended brief to the stronger tier and the mechanical sweep to
the cheaper one; record the reasoning in the card's pairing rationale.

**Strong seating.** When the operator sets [`seating: strong`](../../docs/dispatch-contract.md#strong-seating),
you may choose frontier workers and use the stronger tier for card authoring
and cold reads. Lint omits the `frontier-tier` note and accepts `xhigh`
without an approval line for any role. Still give a reason for a frontier
verifier. Keep cross-family pairing, the Sol 6.1 verifier pin and all other
lint rules. `max` still needs the operator's quoted approval. Model and
effort defaults, budgets, allowances and quota gates stay the same.

**Effort tops out at `high` unless the operator asks for more.** This is
the rule under standard seating, the default. Set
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
gets there sooner. Under standard seating, the default, `card-lint` prints a `frontier-tier` NOTE (never an
error) for either pin; answer it in the pairing rationale by saying why the
role needs the tier.

When a batch reseats a card, probe the new worker's seat for hardware,
network and packages, and update the card's `Requires` lines.

Check the referee and fixer routes as well as the worker and verifier
before a single-provider run.

## 3. Gates

Draw the dependency DAG before ordering the list. Any stage that reads what
another stage writes names it on a `- **Depends on:**` line; a legacy
`- **Gate:** stage-completed:` line is refused on a card that also has
`Depends on`. A card with neither omits both lines (`Gate: none` is refused at
queue time).
Queue order alone gives no ordering guarantee, so declare `Depends on` when
one card must follow another.
Cleanup and migration cards that need a quiet tree gate on `queue-empty`.

When a card's `## Checks` run an earlier batch card's contract before that
card lands, write the row as `red/green after STAGE-ID:` and name that card
under `Depends on`. Strict lint refuses a qualified row whose stage is
missing from `Depends on`. In a serial batch, each card names every earlier
card whose contract its qualified Checks run.

## 4. The parallelism plan

Plan each adjacent pair as serial, pipeline or stacked. These are planning
choices. The tick decides whether an overlap can start under the policy in
force. Plan for ordinary dispatch if any gate holds the overlap.

### Serial

Choose explicit `Dispatch: serial` for shared files or uncertain scope. Keep
both cards serial when either touches `scripts/tick.sh` or `scripts/lib/` as a
planning precaution. A later independent card can start first while the
earlier stage is held by quota. Use `Depends on` where landing order matters.

For example, one card rewrites `docs/setup.md` and the next updates commands
in the same file using the new structure. Give both `Dispatch: serial` and
omit claims. Give the command update `Depends on` naming the rewrite, so it
starts from the landed rewrite.

### Pipeline

The tail worker may start on the base while the head verifier runs. Plan for
one of these two cases.

- **Independent roots.** Put a docs update claiming `docs/setup.md` next to
  one claiming `docs/observability.md`. Omit `Dispatch` for this claims-only
  pair. Both cards must be outside the dependency graph. A card declaring
  `Depends on` or named as a prerequisite is a graph member, even if it is a
  root. A legacy `Gate` alone leaves a card outside the graph.
- **Ready siblings.** Queue a shared prerequisite first, then two adjacent
  docs cards with the same `Depends on` set, each with `Dispatch: pipeline`
  and distinct `Path claims`. The dependency sets must be identical and
  non-empty, the graph valid and all prerequisites proven landed on the base.
  Neither sibling is an ancestor of the other. Before cutting the tail's
  worktree, the base branch must match the head's recorded `dispatch_base_tip`.
  After cutting, both the worktree and the base branch must still match it.
  An unproven or moved base leaves the tail pending for ordinary dispatch.
  The common base check at dispatch is specific to ready siblings. Other
  graph combinations, including parent and child, are ineligible for pipeline.

The tick requires all of the following for both pipeline cases.

1. The tail is the immediately adjacent queue entry and is pending. Both
   cards have non-empty, disjoint path claims, including directory coverage.
   `Dispatch: serial` on either member vetoes pipeline. The tail's legacy
   gate, if any, must be met.
2. A claim on `scripts/lib` or a path below it vetoes pipeline on either side.
   A `scripts/tick.sh` claim vetoes pipeline on the tail. A head claiming
   `scripts/tick.sh` can qualify mechanically with a disjoint tail, though the
   conservative plan is serial. Two recorded pairing failures on either
   member also veto the pair.
3. The worker comparison follows section 2. `AUTOMETTA_PIPELINE_PAIR_ON`
   takes precedence over `pipeline.pair_on` in `.autometta.local.yaml` when
   set to a non-empty value. `family` is the default and invalid-value
   fallback. `target` refines family by model ID for local identities. Cloud
   identities still compare by family. `off` skips only worker alternation.
   For instance, the claims-only example with two Sol workers fails `family`
   and can qualify under an already configured `off`. The head verifier and
   tail worker can draw on the same provider window. Plan around the ensuing
   pressure using the quota rules in force.
4. The shared overlap gates below also pass.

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
- A claims-only tail whose order link is gone and whose verifier is live may head the next pair. Ready siblings never chain.

### Stacked

The tail is an immediately adjacent pending dependant with explicit
`Dispatch: stacked`, `Depends on` and optional claims. For example, queue a
root that adds an export schema with `Dispatch: serial`. Queue its client
update next with `Dispatch: stacked` and `Depends on` naming the schema card.
The client worker can start from the passing schema worker's snapshot with
the schema verifier still running, if the schema is its sole unlanded
prerequisite and the gates admit the overlap.

The current head needs recorded dispatch and a usable snapshot from this
attempt's worker PASS, captured before verification outside reassessment. A
root heading a stack must explicitly declare `Dispatch: serial` to get that
record. Serial on the head vetoes pipeline only. Stacked starts are independent
of the pipeline path vetoes, disjoint-claims check and worker comparison. Keep
the conservative serial plan for `scripts/tick.sh` and `scripts/lib/` work.

The tick needs a valid dependency report with the head as the tail's sole
unlanded prerequisite. A previous stacked attempt recorded on the tail, an
outstanding order link on the head or stacked disablement for the tail's run
prevents a stacked start. Once all prerequisites land, a pending dependant
can start ordinarily from the base under the usual dispatch gates.

The head lands first. The tail may finish its worker on the snapshot and
waits there while the head awaits integration. After the head lands, the tick
replays the tail onto the landed base before its first verifier starts, subject
to the ordinary verifier gates and operator hold. The replay checks the tail's
actual tracked and untracked changes against paths that moved from the snapshot
to the base, counting both names of a rename. Overlap, a replay conflict or
missing input stalls the tail with its work preserved. If the head's recovery
ends without a PASS, the tick preserves a returned `pass` or `partial` tail's
work on its `wip/` ref and returns it to pending for ordinary dispatch once its
prerequisites land. An empty attempt needs no pin. If preservation fails, the
tail stalls with its worktree intact. A replay stall or head failure with a
started dependant stops further stacked starts for that run. After successful
replay, the tail can in turn head a stack once snapshotted and under verification.

### Queue admission and live dispatch

`add-stage.sh` refuses duplicate Dispatch lines, including lines in fenced
blocks, and `Dispatch: stacked` without `Depends on`. Otherwise a root with
claims needs no particular Dispatch value at this insertion check. Omit the
line for claims-only pipeline planning and use explicit `Dispatch: serial`
for serial or to head a stack. A root without claims must declare
`Dispatch: serial`. A claims-only root and a root labelled `Dispatch: pipeline`
with claims both lack recorded dispatch. Admission records `serial` on roots
and dependency cards, `pipeline` only on dependency cards, and `stacked` on
the dependant that opts in.

A card with dependencies omits `Gate` and declares exactly one of
`Dispatch: serial` without claims, `Dispatch: pipeline` with claims or
`Dispatch: stacked` with optional claims.

For both overlaps, the tick tries stacked first, then pipeline, while the
head's verifier is live. This applies when there is no verifier artefact yet
and when the artefact exists but its writer is still running. The tick waits
for the writer to exit before consuming the verdict. Both overlap starts
respect operator hold and require a clear fix loop, no existing pipeline pair
or active stacked dependant, and repo p95 dispatch history from
`state/cost-log.jsonl`. Remaining effective token headroom must cover twice
that p95. The tail must pass the usual quota, budget and network gates in
that order, followed by route admission and worktree checks. Queue admission
alone grants no overlap, and the provider settings and caps in force apply.
Cross-repo parallelism remains independent. Two subscribers with fed queues
can run concurrently under one drain.

When a card re-pins a regression by changing an existing frozen test's
expected result, include every card that runs that regression in the batch
dependency check. Each of those cards declares `Depends on` for the card
that re-pinned it.

### Two build clones

Before a card is queued while the other clone has a batch, run
`bash scripts/card-lanes.sh --shared CARD OTHER...`. Keep a file that both change
in one clone. For any other row, run the Checks of the card that relies on the
file against the change before queueing, or queue both cards in the same clone.

Run `bash scripts/merged-checks.sh --out DIR LIVE CLONE_A CLONE_B` whenever
both clones are idle and always before a cutover. Use a fresh report
directory outside the checkouts. Report the reds to the operator. A red
blocks nothing by itself; the operator decides about the cutover.

The command sweeps every frozen smoke first, then runs the landed Checks. A
Check that is exactly `bash scripts/NAME-smoke.sh` takes the sweep's result
and is not run again. The report lists each one with its cards, exit and
seconds, and says how much time that saved. A Check with an argument or an
environment prefix, a smoke with no frozen block and one listed in
`scripts/known-red-smokes.tsv` still run as Checks.

## 5. Spend plan

Size preparation by card tier according to
[Preparation by card tier](../autometta-card-review/SKILL.md#preparation-by-card-tier).
An ordinary card need only allow for the preparation steps it will run.

Estimate the batch from `state/cost-log.jsonl` (median per role, and the
p95 for the headroom rule). Where a comparable card has landed, take the
spend basis from its measured cost in the cost log and name its stage id
and figure in the run design. `autometta cost-tolerance show <repo>` prints the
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

Before the first card is queued, write one receipt for the batch in the
target repo at `state/prep-receipts/BATCH.json`, creating the directory if
needed. Run `autometta prep-usage --since START --source ROLE FAMILY FILE ...`
and send its output to that file. Include a source with role `preparation`
for the parent chat and each author, and role `cold-read` for each cold read.
Claude Code keeps subagent transcripts under the session's `subagents/`
directory.

At hand-back, write a second receipt at
`state/prep-receipts/BATCH-hand-back.json` using the same command with the
role `attendance` for the attending chat, from admission onwards. Keep the
first receipt as requested by card review. Name both receipts in the handover.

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

Report any `operator_hold` before queue review, whether held, armed or
scheduled. Only `autometta release` lifts it, and a release needs the
operator's word.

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
