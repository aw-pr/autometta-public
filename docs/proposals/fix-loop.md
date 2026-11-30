# A bounded fix loop for each stage

> **Status: approved by the operator, 2026-11-30.** Operator design
> conversation, written up by the orchestration chat. The operator answered
> the five contested decisions the same day (see "The operator's answers") and
> accepted the rest as recommended. Nothing here is built. If it lands it
> amends the negative list owned by
> [orchestrator-role-review.md](orchestrator-role-review.md) and meets the two
> conditions [controller-retired.md](controller-retired.md) set for a
> dispatched recovery role to return. Ledger entry P-20261130-b29c. The batch
> is in `stage-cards/PLAN.md`, "Fix loop batch 198-206".

## What the operator asked for

Runs keep stopping. Each card should carry a loop that is missing today:
worker, verifier, then a fix loop that repairs what the verifier found and has
it verified again, with about ten rounds before the stage fails. A fix-loop
agent runs that loop so the run's orchestration chat does not fill its context
doing repairs. That agent may make small fixes and unfreeze some tests inside
guardrails. The next card starts when the previous worker finishes, so one
card's fix loop overlaps the next card's worker, and the orchestration chat
takes the merge conflicts that follow. Decisions are logged and the agent's
recommendation is normally taken. Model choices should be checked against the
log, including whether some seats run on too low a grade.

## Evidence

Measured on 30 November 2026 from the cost logs of 17 subscriber repos
(20 June to 30 November, 825 worker and 818 verifier dispatches), the archived
verdicts under each repo's `state/uat/`, 175 escalation files and the tick's
source. Costs are the cost log's list-price estimates, not invoices. The
scripts and tables are machine-local receipts under
`state/uat/2026-11-30-fix-loop-review/`. The FAIL classification was made by
a Sonnet subagent reading verdict prose, with three verdicts checked by hand.

**How stages end.** 521 stages have a recorded verdict. 355 passed on the
first verdict (68%), 113 on the second (22%), 31 on the third or later (6%)
and 22 never passed (4%).

**More rounds keep working.** Of 165 stages whose first verdict was FAIL, 157
reached a second verdict and 113 passed it (72%). 41 reached a third and 26
passed (63%). Six reached a fourth and three passed. Two reached a fifth and
both passed. The three-attempt policy stops counting there, so the log cannot
say what rounds six to ten would do. Each of those later rounds followed a
diagnosis by an orchestration chat, and sometimes a re-brief or a test
correction. They show that diagnosed rounds keep working, not that
unattended ones will.

**What a FAIL was about.** Verdict text survives from 19 October only, for 76
of 228 FAILs. In those 76: a small, local implementation defect 37; a wrong or
ambiguous card 12; a structural implementation failure 11; the seat or
environment 10; a wrong frozen test 4; scope 1; verifier error 1. About 25
more are known only from the escalation's ack line and lean the other way:
frozen test about 9, card about 9, environment about 6, implementation about
2. Taken together, about four FAILs in ten are small code defects, about a
third are the card or its frozen test, and about one in six is the seat.

**Consecutive FAILs.** The commonest pattern is a new variant of the same
class each round (contract-crawler 35, jev 02, emergence-lab 171, autometta
187, 191 and 194). Four stages show a regression introduced by the previous
repair (autometta 180, 192, 193, cat-herdr 04). A finding that persists
unchanged is rare.

**What a repeat costs.** Attempts after the first took 32% of worker and
verifier spend ($1,216 of $3,784). A repeat worker dispatch costs a median
0.54 of the first and runs 0.69 as long. After a worker that reported pass,
it costs 0.35 and runs 0.55 as long. A repeat is cut from the base branch
with the earlier work restored by instruction (`scripts/tick.sh`
`ensure_run_worktree`); nothing passes the verdict to the worker except card
text the chat appends.

**Where the time goes.** A stage with one verdict has a median lead time of
13.9 minutes, 13.2 of them agents working. A stage with two or more verdicts
(158 stages) has a median lead time of 86 minutes against 35 of work, and
half of them are idle for more than half of it. The waits are a tail. After
a FAIL the next worker starts within a median 16 minutes, but 37 of 186
FAILs waited more than four hours, and 15 stages hold three quarters of all
the elapsed time. That idle time is not all waiting for a chat: it also
holds cap halts that last until the UTC day turns, quota pauses and stages
parked for an operator's ruling.

**Why runs stop.** 29 halts between 23 October and 30 November: 13
`failure-cap`, 13 `token-cap`, three others. Every verifier FAIL adds one to
`consecutive_failures` (`scripts/tick.sh`, `_process_verifier_artefact`), the
cap is 3, and it counts across unrelated stages. On 26 November three
unrelated first-attempt failures halted this repo. Eight stages were parked
at the three-attempt ceiling, seven of them here (183, 185, 187, 189, 191,
193, 194). Four of the seven were then carried on under a new card that
supersedes the parked one (191 for 185, 192 for 189, 194 for 187, 195 for
194), each with its own preparation, frozen test and worker cut from the
base. Three are still parked. The ceiling did not end the work; it turned
the next round into a new card.

**The repair routes already exist.** `phat-controller.sh recovery-plan`,
`repair-activity` and `reassess` let a chat make one child commit on the
preserved attempt and send it straight to a fresh verifier, with mechanical
checks in `scripts/lib/reassessment.py`: a `repair` commit may not touch the
card, the test file or a frozen block, and an `oracle` commit needs four
proofs that a valid case was rejected before, is accepted after, and an
invalid case is still rejected. Only a chat can drive them.

## What the evidence does to the request

1. **"The worker is almost there" is true about half the time.** A fixer that
   only writes code answers about four FAILs in ten. A third need a ruling on
   the card or the test before any code changes, and no number of fix rounds
   supplies that. The loop therefore needs a way to say "this is not a code
   problem" on its first round, not its tenth.
2. **The saving is attention and the tail, more than tokens or the median.**
   Two thirds of first FAILs already pass on the second verdict, that second
   attempt already costs about a third of the first, and at the median it
   starts within a quarter of an hour. What the loop removes is the tail
   (one FAIL in five waits more than four hours), the chat's own context
   spent on repairs, and the parkings at the ceiling.
3. **Small is not the same as converging.** 194 took three rounds with Fable
   and Opus workers, each repair correct and each verdict a narrower edge. A
   loop needs the fixer to sweep the class it was shown, the verifier to tie
   every finding to a criterion or rule of the card, and a stop when the same
   criterion keeps failing.
4. **Ten is a ceiling the data cannot check.** The pass rate per extra round
   stays at a half or better up to the fifth, on very few stages. What
   bounds the loop has to be a spend allowance and a no-progress rule; the
   retired controller looped 101 passes and 42.7M tokens on one card with
   neither.
5. **A persistent fix-loop agent moves the context problem down one level.**
   Ten rounds in one session is the same saturation in a smaller room, and it
   puts the verifier under an agent that wants a PASS. The loop's
   book-keeping is mechanical and belongs in the tick. The judgement belongs
   to short dispatches that read the loop's record from disk.
6. **The loop fixes the smaller of two halt causes.** It removes most
   `failure-cap` halts if rounds inside it stop counting as run failures. It
   does nothing for `token-cap` halts, which outnumber them over the long
   record, and will add to them unless its spend is planned. Configuration
   comes first ("Caps and attendance").
7. **Parallel start is the smaller lever and the riskier one.** See the last
   section.

## The design

Four dispatched roles, each a fresh context, each through the existing spawn,
auth-route, registry and cost-log paths. The tick moves the stage between
them.

| Role | Seat | Reads | May change |
| --- | --- | --- | --- |
| Worker | As today | The card | The deliverables |
| Verifier | As today, other family from the worker | Card, tree, loop record | Nothing. Each failed criterion now carries a failure class, the wider defect class and the criterion or rule it breaks |
| Fixer | The worker's identity and sandbox, in the standing run worktree on the preserved commit | Card, verdict, diff since the base, loop record | The deliverables only. Never the card or a frozen block |
| Referee | The other family from the fixer, frontier tier | Card, verdicts, loop record, the fixer's dispute | The frozen test and its digest line, under the proof rules below |

**One round.** A FAIL verdict arrives. If every failed criterion is classed
`implementation`, the tick dispatches the fixer. The fixer reproduces the
failure red, sweeps the class the verdict names, repairs, shows green, and
writes a short envelope: `fixed`, `dispute` (the test or the card is wrong,
with evidence) or `blocked`. The tick commits the fixer's diff as one child
commit with the fixer as author, runs the checks `reassess` runs today, and
dispatches a fresh verifier with the reassessment context. Every verdict is a
full verdict on the whole card. There is no partial pass.

**When the referee is called.** A failed criterion classed `oracle`, `card` or
`environment`; a fixer `dispute`; or the no-progress rule. It returns one
decision in the existing decision form: re-verify the same candidate on
supplied evidence, correct or tighten the frozen test, continue with a
sharper brief (optionally one tier up), or park with the smallest decision
the operator must make and a recommended answer.

**Bounds.** Another round is dispatched only while all of these hold:

- fix rounds used are below the card's `Fix rounds` (default 10, the
  operator's figure, watched for its first week: the loop record gives the
  rounds each stage used, and the default is revisited on that data);
- loop spend is below the card's `Loop allowance` (default three times the
  card's one-attempt spend basis);
- the same criterion has not failed in three verdicts running without a
  referee decision since;
- every existing gate passes: budget, quota reserve and pace, network
  preflight, schedule stop and the run's mandate deadline.

**Stopping.** A stage that leaves the loop without a PASS becomes
`verifier_failed` exactly as today, with a recorded stop reason and its work
preserved, and writes one escalation. That is the only loop event an
orchestration chat is shown. Rounds inside the loop write lifecycle records
but are not delivered to chats.

**Counting.** A FAIL inside the loop does not touch `consecutive_failures`. A
stage that leaves the loop without a PASS counts once. Independent stages go
on dispatching past a parked one, as they do today.

**The record.** `state/uat/<stage>/fix-loop.jsonl`, one line per transition:
verdict consumed, classes, fixer dispatched, candidate commit, referee
decision and reason, stop. It is what the fixer and referee read in place of
a conversation, and it is the decision log the operator reads at hand-back.
A landing whose frozen test was changed carries
`Autometta-Contract-Amended: <old digest> <new digest>` in its trailer block
and both digests on the card.

**What the fixer cannot do.** Edit the card or any frozen block. The existing
repair-route check refuses such a candidate before a verifier is armed, so
it costs the round and nothing lands. Card 199 gives a worker's first
candidate the same treatment at the verifier's preflight, where today it
halts the repo. The external evidence is direct: agents given more
submissions cheat slightly more, Claude-family models mostly by editing
tests, and an explicit way to say "this test is wrong" cuts that sharply
(ImpossibleBench, arXiv 2510.20270). `dispute` is that way out.

**What the referee can do to a frozen test.**

- Always, logged and flagged at landing: a correction that leaves the
  approved criteria, thresholds, coverage and evidence independence
  unchanged, under the four proofs `reassess` already demands; and an
  addition that only tightens, every earlier assertion still present.
- Under `Amendment authority: decide-and-flag` (the default, by the
  operator's answer): for a change of meaning (a new tolerance, narrower
  coverage, a choice between two readings, a criterion that cannot be met
  as written) the referee applies its proposal and the stage continues. The
  verifier is told what changed and must FAIL the stage if the change
  removes something the Objective asks for. Every such change is recorded
  on the card and in the loop record, carried in the landing trailer, and
  listed for review at hand-back.
- Under `Amendment authority: park` (set on a card or for a run): a change
  of meaning parks, with the referee's proposed text appended by
  `propose-amendment`.

## Decisions for the operator

Each is worded so that "yes" accepts the recommendation.

| # | Today | Proposed |
| --- | --- | --- |
| 1 | "The tick is not a blind model-fixer loop"; recovery is chat-managed | The tick runs a bounded fix loop per stage. It is bounded by a spend allowance and a round ceiling recorded on the stage, so "budget file, not retries" still describes what stops it |
| 2 | Two dispatched roles. The controller agent is retired until a spend bound per episode and a seat that can write git exist | Two more dispatched roles, fixer and referee. The loop allowance is the spend bound, and the tick writes every commit |
| 3 | Only the orchestrator may correct and re-freeze a frozen test | The referee may, under the same four proofs, and may tighten. For a change of meaning it decides and flags by default; a card or run may say `park` |
| 4 | Every verifier FAIL counts towards the run-wide failure cap of 3 | Rounds inside the loop do not count. A stage that leaves the loop without a PASS counts once |
| 5 | Three total worker attempts per stage | Ten fix rounds, inside a loop allowance of three times one attempt, watched for the first week |
| 6 | A repair may step the pairing down a tier and never up | The referee may step the fixer up one tier in the same family, once per stage, inside the allowance. Never another family or auth route |
| 7 | No chat resolves a merge conflict without the operator saying so in the conversation | A chat may resolve a landing conflict when the run's start prompt allows it, and the resolved tree is a new candidate that needs a fresh PASS. The tick still never resolves one |
| 8 | Pipeline pairs: two cards, disjoint claims, no dependency between them | A stacked start for one dependent card behind its head, carded now as 206 so it can be tried on this week's large runs ("Parallel start") |
| 9 | Pairing guidance lives in two skills; nothing checks it | Model placement as set out below, with a lint note for a worker below the frontier-reasoning tier on a harness-core card |
| 10 | Daily token caps from 650,000 to 600M a repo, host default 100M; a breach halts until the UTC day turns | The daily cap becomes a runaway backstop: host default 2,000M, lower resting caps removed, failure cap 5 for now. Applied 30 November 2026 ("The operator's answers") |
| 11 | YOLO asks whether to carry on into the next Claude session window, default no | Default yes. Applied 30 November 2026 in `skills/yolo/SKILL.md` (P-20261130-7dd6) |

## Model placement

**What the log shows.**

- Among pairs with at least 15 stages, a GPT worker under a Claude verifier
  passed first time 82 to 88% of the time, and a Claude worker under a GPT
  verifier 45 to 65%. Smaller pairs fall outside both ranges. No stage was
  verified both ways, so the log cannot separate a stricter GPT verifier
  from a weaker Claude worker.
- With the worker held at GPT-6.1 Sol, an Opus 5.5 verifier passed 82% first
  time (39 stages) and Sonnet 5.5 passed 88% (50). With the verifier held at
  GPT-6.1 Sol, an Opus 5.5 worker passed 65% first time (46) and Sonnet 5.5
  passed 45% (40).
- Under that same verifier a Sonnet 5.5 worker landed a stage for $2.09 and
  7.7M tokens at 1.80 dispatches, and an Opus 5.5 worker for $3.23 and 8.4M
  at 1.27. Neither parked more than 4%. Cards are not assigned at random,
  and harder ones go to Opus, so this flatters Sonnet by an unknown amount.
  As far as it goes, the cheaper worker costs less money and the same
  tokens on ordinary cards. What it costs is attempts, and attempts are
  what stop runs today.
- On harness-core cards the grade was too low. Sonnet 5.5 workers under a
  GPT-6.2 Sol verifier on cards 183 to 193: seven stages, 21 worker
  dispatches, one landed (192, on its third verdict). Together they took 76M
  tokens and about $24 at list price, so the loss was days and operator
  attention, not money. Nine of the eleven structural FAILs in the
  classified sample come from three of those cards.
  `skills/autometta-weekly-review/SKILL.md` already says to default to "a
  premium pairing and a Claude verifier" for anything under `scripts/` or
  `skills/`; that batch had neither, and nothing checks.
- A stronger worker is not the whole answer there. 194 failed three times
  with Fable 5.2 and Opus 5.5 workers, each on a small defect correctly
  repaired. That is the case the loop is for.
- GPT-6.2 Astra as worker passed 19 of 19 first time, at $4.51 a landed stage
  under an Opus 5.5 verifier. GPT-6 Astra as verifier was the dearest seat
  per landed stage ($33 for the whole stage behind an Opus 5.5 worker, 10
  stages, on hard cards), because each of its findings costs a worker
  dispatch from the base today.
- The findings of the strict GPT-6.2 verifiers were real. Of 37 classified
  FAILs from GPT-6.2 Sol and Astra, 33 were implementation defects and two
  were the seat. The Codex verifier seat has its own cost: nine of the ten
  seat or environment FAILs in the sample came from it, because its sandbox
  denies what some checks need. A seat check at card review prevents them.
- **Nothing measures a false PASS.** One card in about 2,500 carries a
  `Fixes:` line, and no `autometta retro-grade` report exists in any
  subscriber checkout. The line in
  `skills/autometta-run-design/SKILL.md` that calls checking criteria a
  reading task for a cheaper verifier is untested.
- Haiku, Luna and local weights have too few dispatches to judge: 13 local
  worker dispatches, 11 of them stalled.
- `scripts/models.sh` defaults trail the registry: Fable resolves to 5.1,
  Haiku to 4.5, the Codex default to GPT-6.1 Sol, and the verifier panel
  labels name Opus 5. A card that names a tier word without a slug gets the
  older model.
- `skills/autometta-requeue/SKILL.md` steps a repair down by editing the
  stage record's worker and verifier. The spawn scripts read the card
  (`scripts/spawn-worker.sh`, `extract_worker_identity`), so by reading the
  code that edit changes quota gating and attribution and not the model that
  runs. Not reproduced.

**Placement.**

| Seat | Recommendation | Basis |
| --- | --- | --- |
| Worker, ordinary card | Sonnet 5.5 or GPT-6.2 Sol at medium | Cheapest per landed stage with the verifier held fixed; extra rounds stop mattering once repairs are automatic |
| Worker, harness-core, concurrency or UI card | Frontier-reasoning tier at least (Opus 5.5 or GPT-6.2 Sol at high); Astra or Fable where the card spans several surfaces | 183 to 193; the existing premium-pairing rule |
| Verifier, harness-core card | GPT-6.2 Sol or Astra at high where the card's commands pass a seat check under the Codex sandbox; Opus 5.5 at high otherwise | Their findings were real defects, and the loop makes that strictness affordable. This departs from the weekly-review skill's "Claude verifier"; card 205 reconciles the two once card 204 reports |
| Verifier, ordinary card | As now. No verifier moves down a tier on cost grounds until card 204 reports | No false-PASS measurement exists |
| Fixer | The worker's model for the first rounds; one tier up, once, on the referee's decision | Judgement. The one recorded step-down (promo-flow 70, Opus to Sonnet) needed the same attempt again |
| Referee | Fable 5.2 or GPT-6.2 Astra at high, the other family from the fixer | It exercises authority the operator held; about one FAIL episode in three reaches it |
| Queue moves, counting, routing | No model | Mechanical work belongs in the tick |

## What other harnesses do

Surveyed 30 November 2026 by a subagent, partly through summarising fetches.
Sources are listed at the end; treat the detail as secondary.

- **Fresh context for every round, state on disk.** The Ralph loop and
  Anthropic's long-running harness both restart the agent each round and
  keep state in files and git. This design follows them.
- **A short cap with a visible give-up.** Aider stops at three reflections
  and hands back. Work on turn limits (arXiv 2510.16786) found a lower
  starting limit with one bounded extension cheaper than one high cap, which
  is the shape of decision 5.
- **The fixer's authority limited to a status.** Anthropic's harness lets the
  agent flip only a `passes` field and calls editing tests unacceptable.
- **Repair rounds get cheaper when the work is kept.** Anthropic's planner,
  generator and evaluator write-up reports three build rounds at $71, $37
  and $6.
- **Reviewer and fixer bots can loop for ever.** Devin's documentation warns
  of exactly that and ships loop prevention.
- **Speculative queues pay for their failures.** Zuul halves its window on a
  failure and rebuilds everything behind the failed change; Graphite evicts
  the failing stack and cancels what depended on it. Gas Town's refinery
  serialises merges.
- No source measured how many fix rounds are useful, or compared a stronger
  reviewer against a stronger implementer.

## Parallel start

The request is that card N+1's worker starts when card N's worker finishes.
For cards with disjoint path claims and no dependency that is what a pipeline
pair does today. It is not what most queues here look like: in the three
days of tick log that survive, one pair formed and 20 distinct pairs across
the fleet were refused because the cards were members of a dependency graph.
Overlapping dependent cards means cutting N+1 from N's unverified branch and
rebasing it each time N's fix loop moves, which is where the conflicts come
from.

Three reasons to take it second:

- It is not what makes runs last days. A stage that passes first time takes
  a median of 14 minutes, so a chain of 20 cards is under five hours of
  agent work, and overlapping each verifier with the next worker saves about
  six minutes a card. Runs last days because of halts, quota pauses and
  parked stages, which a stacked start does not touch.
- It is the subsystem with the worst record. Cards 187 and 194 are pairing
  and landing order, and took six FAIL verdicts between them before 195
  landed the work.
- It spends windows faster. Six pause windows on provider limits are already
  recorded in this repo's budget file.

The operator's answer was to start now, while large runs are there to try
it on. So the rules below are the brief for card 206. They do not need the
fix loop and they compose with it.

| Rule | Situation | Result |
| --- | --- | --- |
| S1 | Card T names exactly one unlanded prerequisite H in `Depends on` and declares `Dispatch: stacked`. H's worker has exited with a pass envelope and H is being verified or repaired | T may start, once the quota, budget and network gates pass and budget headroom covers two large dispatches. One stacked card behind a head at a time, and T heads nothing |
| S2 | T starts | T's worktree is cut from H's run-branch tip, and the stage records the head and that tip |
| S3 | T's worker finishes before H lands | T waits. Its verifier never starts on a tree that does not hold H's landed change |
| S4 | H lands with the tip T was cut from | T is brought onto the base mechanically and verified |
| S5 | H's branch moved after the cut (a repair) and H then lands | T is rebased onto the landed base. Disjoint files: mechanical, then verified. A shared file or a conflict: T stalls with its work preserved, and a chat may resolve it, a fresh verdict being needed either way (decision 7) |
| S6 | H leaves verification without a PASS | T is held with its work preserved and counts no failure. It is offered that work again when H lands, or is requeued from the base if H is abandoned |
| S7 | A stacked rebase fails, or a head parks with a dependant started | No further stacked starts in that run. This is the Zuul rule: the window shrinks on failure |
| S8 | Any landing | Head first, always. Every rule of cards 194 and 195 binds |

What to watch in the first week: how often S4 holds against S5, how many S5
rebases stall, and the tokens spent on dependants that S6 held.

## Caps and attendance

During the review the operator added two points: token caps can rise a long
way because the Claude session limit already acts as a buffer, and a YOLO
run should carry on through Claude session stops by default.

**What the settings show.**

- Token caps are the other half of the halts: 13 of 29 in the escalation
  record, and 36 `token-cap` halts against 15 `failure-cap` halts in the
  budget files of ten repos since August. Resting caps run from 650,000
  tokens (mcp-hub) and 20M
  (contract-crawler) to 600M here, over a host default of 100M.
- Of 1,012 worker and verifier dispatches since 1 October, 1,010 ran on a
  subscription route, one on an API key and one on local weights. A token
  cap protects almost no money today. It is counted in cache-inclusive
  tokens, more than nine tenths of them cache reads, which track neither
  money nor a provider window.
- The session limit is a buffer for a burst and not for the week. The
  mandate's reserve is `claude_window: 5-hour`, which holds dispatch at 90%
  of the session. The weekly pace gate is `action: observe` and lists Codex
  only. Nothing in the harness holds Claude's weekly window.
- On the one pair of readings recorded in this repo's budget file (a worker
  dispatch on 28 November, shared account), the five-hour window moved 36
  points while the weekly window moved 5. A session run to its ceiling is
  then about an eighth of the week, and eight of them are 40 hours of
  continuous running. One sample; read it as an order of magnitude.
- Declining carry-over never stopped a queue. The tick restarts dispatch at
  the session reset whoever is watching (P-20261116-4c12), so the old
  default left the same run going unattended.

**Decision 10, token caps.** Raise them and say what they are for. The daily
cap becomes a backstop against a runaway, set well above a heavy day: a host
default of 2,000M against a heaviest recorded day here of 628M, with the
lower resting caps removed. What stops ordinary overspend is finer and
already exists or is in this batch: the per-dispatch outlier kill, the loop
allowance per stage, the failure cap and the session reserve. Two
conditions:

1. A brake on Claude's weekly window before the caps go up: `claude` added
   to `window_reserve.pace.families` with `action: hold`, or the operator
   saying plainly that a run may spend the week, as in a burn week. Without
   one, higher caps and default carry-over together empty the week in about
   two days, and the operator's own Claude sessions stop with it.
2. A repo moved to a metered API route gets a deliberate money cap again.
   `autometta auth status` should warn when a repo is in `api` mode under
   the backstop default (card 205).

The same budget file holds `consecutive_failure_cap`, 3 today. Until card 201
changes what it counts, an interim value of 5 for a run with a chat
attending would have let the 26 November run past three unrelated
first-attempt failures. It is the operator's figure to set.

This is configuration the operator owns (the host `config.yaml` and each
repo's `state/budget.json`), not a card. It is applied on the operator's yes
with the values before and after recorded.

**Decision 11, carry-over.** Done as asked. The start question now defaults
to yes and the operator may still decline. A weekly or model-scoped limit
still ends the run, and the three-pause rule and the stop time are
unchanged. The twelve-hour wake-up lease still bounds any one attendance,
which is the real limit on a run that lasts days and one more reason the
repair loop belongs in the tick.

## The operator's answers

30 November 2026, in the conversation: "1. decide and flag, 2 try a flat 10
first but we'll monitor this weeek. 3. start now we might as well test it out
while we have big runs. 4 agreed 5 okay."

| Asked | Answer | Where it lands |
| --- | --- | --- |
| A change of meaning to a card or test: park, or decide and flag | Decide and flag | `Amendment authority` defaults to `decide-and-flag` (card 202) |
| Rounds: five with one extension, or a flat ten | A flat ten, watched this week | `Fix rounds` defaults to 10 (card 201) |
| Parallel start: later, or carded now | Now | Card 206, rules S1 to S8 |
| Token caps | Agreed | Host default 100,000,000 to 2,000,000,000 and every repo's own cap removed, applied the same day |
| Failure cap: 5 until the loop lands | Agreed | `consecutive_failure_cap` raised to 5 in every enabled subscriber's budget file where it was lower (3 in most, 1 in mcp-hub), applied the same day. emergence-lab keeps the 8 the operator approved for its run. Disabled subscribers were not touched |

The values before and after are in
`state/uat/2026-11-30-fix-loop-review/caps-before-after.json` on the host.
The operator did not choose between a weekly brake on Claude and letting a
run spend the week, so the pace gate is unchanged: it observes, and lists
Codex only. On the day the weekly Claude window stood at 11% used and the
Codex weekly window at 87%, resetting on 2 December.

## What this does not fix

- `token-cap` halts are not fixed by the loop. Decision 10 addresses them
  directly; the loop allowance makes the worst case of a batch computable.
- Card and frozen-test defects, a third of FAILs. The referee shortens them
  and card review still prevents them.
- Seat and environment faults. A referee can only park those.
- Quota windows.

## Proposals this would close or absorb

P-20261117-0d2e, P-20261126-d113, P-20261126-79bd, P-20261126-ea6f,
P-20261127-52b8, P-20261117-d8d6, P-20261127-a4d1, P-20261130-d99a. It needs
P-20261130-f645 fixed first, which is card 199a. Reading the code for that
card showed the same stale record is also a way for `merge-awaiting` to land
a candidate that failed verification. It has not been reproduced, and no
subscriber's state held such a record on 30 November 2026.

## Sources for the survey

- Anthropic, building effective agents: https://www.anthropic.com/engineering/building-effective-agents
- Anthropic, harness design for long-running apps: https://www.anthropic.com/engineering/harness-design-long-running-apps
- Anthropic, effective harnesses for long-running agents: https://anthropic.com/engineering/effective-harnesses-for-long-running-agents
- Aider, lint and test loop: https://aider.chat/docs/usage/lint-test.html
- Devin, bot comment settings: https://docs.devin.ai/product-guides/bot-comment-settings
- Thoughtworks Radar, Ralph loop: https://www.thoughtworks.com/radar/techniques/ralph-loop
- ImpossibleBench: https://arxiv.org/abs/2510.20270
- Turn limits for coding agents: https://arxiv.org/abs/2510.16786
- Zuul, gating: https://zuul-ci.org/docs/zuul/latest/gating.html
- Graphite, merge queue optimisations: https://graphite.com/docs/merge-queue-optimizations.md
- Steve Klabnik on Gas Town: https://steveklabnik.com/writing/how-to-think-about-gas-town/
