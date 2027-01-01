# The tick loop: pass-2 design

This is the design and operating record for the autonomous-loop layer that sits on top of the pass-1 dispatch contract. It began as the brief for the stage-5 implementation and has been kept in step with the scripts since they shipped; where the two disagree, the scripts win and this doc is the thing to fix.

The pass-2 layer is the tick loop: a cron-supervised tick that reads state,
makes one transition, writes state and exits. There are two roles: the tick, and the
operator's orchestration chat, which works the escalations the tick writes.
The scheduled **phat-controller** agent that once sat between them is retired
(section (k)).

## Anchoring

Every decision in this document is traceable to one of:

- A memory entry under `memory/decision-*.md` or `memory/feedback-*.md`.
- `docs/philosophy.md` (the load-bearing beliefs).
- `docs/dispatch-contract.md` (the pass-1 protocol the loop must preserve).

Decisions that did not exist before this stage are listed at the bottom under "New decisions banked by this stage" and have a matching memory entry in the same commit.

## (a) What a tick is, and what one tick does

A tick is a single non-interactive invocation of `autometta tick`, which delegates to `scripts/tick.sh`. The tick:

1. Reads the current `state/state.yaml` of the repo it is operating on.
2. Reads the current `state/budget.json` of the same repo.
3. Checks the budget. If the repo has reached its resolved token cap, `clock_tick_cap`, optional `idle_tick_cap` or `consecutive_failure_cap`, the tick latches the halt in `state/budget.json` (`halted: true`, `halt_reason`) and exits without dispatching.
4. Selects one queue transition per stage to make. Normally this is serial:
   advance the `current_stage`, or claim the next `pending` stage when none is
   in flight. When a verifier lands stage N, that stage is terminal and the
   same fire may claim eligible stage N+1: nothing about N can be re-read by a
   later fire. The one bounded exception is a declared pipeline pair: while
   verifier N is live, the tick may dispatch worker N+1 and record both
   flights by stage id. It never starts a third stage.
5. Updates `state.yaml` and `budget.json` atomically. "Atomically" means: write to a temp file in the same directory, then `mv` into place. The `mv` is the atomicity primitive on POSIX filesystems given same-directory restraint.
6. Snapshots the state update onto the `autometta/state` ref, authored as `Phat Controller <phat-controller@local>`: the loop writes the snapshot, not a model, and `agent-whoami` would name whichever family's config it fell through to. The committer is whatever git is configured with. It does this with git plumbing and never checks the branch out: see (j).
7. Exits. A pending fleet request can start the next tick before the scheduled heartbeat.

A tick makes one transition per stage, not two transitions on the same stage
within a fire. This is the "cron + tick > daemon" belief from
`docs/philosophy.md`: the cron schedule defines the loop and the script is a
one-shot, while a terminal landing may release the next stage without a fire
that can learn anything new about the landed one.

### Tick cost model

The floor for an idle fleet tick is controller-wide work plus the per-repo
work. On 2026-09-01, three six-subscriber runs measured 90.20s, 90.22s and
91.54s wall time, with 63-64s user and 30-31s system time. The high system
share pointed to process creation rather than YAML parsing, quota reads,
state hashing or an explicit sleep.

The profile isolated the cost to the installed-build comparison inside
`heartbeat.sh`. It walked and SHA-256 hashed the installed and checkout trees
once for every subscriber, even though both trees are controller-wide facts.
Measured directly on the same host, that one comparison took 14.65s / 10.33s
user / 4.76s system, then 14.35s / 10.24s / 4.70s, then 14.25s / 10.25s /
4.57s. Six copies explain the observed floor.

`tick.sh` now obtains one sanitised build-check JSON result per fleet fire and
passes it to each heartbeat. Every repo still writes its own heartbeat report
and receives the same build-drift verdict; only the repeated tree walk is
removed. The resulting model is `fixed tick work + one build comparison`,
rather than `fixed tick work + subscribers × build comparison`. The offline
six-repo cost smoke uses a one-second stand-in for that comparison: the
pre-change path took 9.51s with six calls; the cached path took 3.81s with one,
below its 6.0s fixture budget. The fixture leaves every repo idle, with one
`idle_ticks_used` increment and no `clock_ticks_used` increment.

The cost smoke is deliberately a regression guard, not a substitute for a
live fleet measurement. Re-measure three clean live runs after installing the
changed build before changing the LaunchAgent cadence. Record wall, user and
system time together, because a later regression may move cost between those
categories without changing wall time.

### The effective period, and why the plist interval is not the whole story

launchd does not overlap fires of the same LaunchAgent job.
Card 100 cut an idle six-repo bench fire from 90s to 18s. The installer
defaults to an interval of 300 seconds. A live
four-subscriber fire with one stage in flight measured a median of 46 seconds on
2026-09-02 and 2026-09-06.

In the tick logs the next fire started about one interval after the last one
ended. The median gap was 302 seconds across about 3,000 fires shorter than
150 seconds (card 391, P-20261224-0b70). After a short fire the period has
therefore been about `fire_duration + plist_interval`. Shorter gaps followed
some slow fires and remain unexplained. A queued scan can start a fire sooner.
A stage needs three to five fires to land, so the loop's own latency
is `effective_period × (3..5)`.

### Profiling a fire (card 114)

`AUTOMETTA_TICK_PROFILE=1 scripts/tick.sh` runs subscribers one at a time and
emits one log line per repo per
phase (`profile repo=<r> phase=<p> ms=<n>`) plus a fire summary line
(`profile fire total_ms=<n>`), all through the ordinary `log()` path so they
land in the controller log alongside everything else. Unset, the flag costs
one `[[ ]]` test per phase boundary and nothing else. The phases share a
single running mark rather than an independent start/end pair each (see the
comment on `profile_lap` in `scripts/tick.sh`), so consecutive phases tile
the fire's wall clock with no unmeasured gap between them and their `ms`
values sum to within a few percent of the fire's own real time.

`scripts/tick-profile.sh` runs one fire with the flag on and prints a cost
table sorted by phase cost, ending with a `TOTAL` row and the fire summary
line. It reads the same `AUTOMETTA_ROOT` / `PHAT_CONTROLLER_HOME` overrides
`tick.sh` itself does, so it can be pointed at a throwaway fixture fleet
instead of the operator's live one.

A four-repo offline fixture run (`scripts/tick-profile-smoke.sh`'s fleet)
measured, per repo, before the fix in this card:

| phase | ms (typical) |
| --- | --- |
| `dispatch` (queue read, decision, `commit_state_branch`) | ~320-360 |
| `heartbeat` | ~85-130 |
| `retention` | ~110-135 |
| `subscriber-read` | ~20-30 |
| `lock` | ~5-15 |
| `tmux-viewer` | ~15-20 |
| `vendor-stale` | ~4-10 |

`dispatch` was, and remains, the largest phase per repo. Inside it, every
tick -- including an idle one that changed nothing but its own bookkeeping --
paid a full `commit_state_branch` write: state.yaml's `tick_count` and
`last_tick_at`, and budget.json's `idle_ticks_used`, are odometers bumped on
every fire, so the pre-existing tree-comparison short-circuit in
`commit_state_branch` never matched and every idle tick committed onto
`autometta/state` (roughly nine git subprocesses plus an `agent-whoami`
shell-out). The fix stages a second, throwaway comparison tree with just
those three fields stripped from both the current capture and the parent
commit; when that comparison also finds nothing changed, the commit is
skipped. Everything else captured -- the rest of state.yaml and budget.json,
`state/verifiers`, `state/envelopes`, `state/handoffs`,
`state/facts-pending.jsonl` -- still participates in the comparison
unstripped, and a real change to any of it still produces a real commit with
full, unstripped content; only the decision to commit is affected, never
what a commit holds. `tick_count` itself, and what the tick decides to
dispatch, are unchanged: a second consecutive idle fire still increments
`tick_count` and still writes no new commit to the state snapshot branch.

### Pipeline pairs

When a verifier starts with an adjacent pending candidate, the tick requests
one follow-up fleet scan. A stacked dependant needs a head snapshot. A pipeline
candidate needs disjoint claims and must pass the serial-path checks. Requests
coalesce in the existing launchd queue. The next tick checks the live verifier
and all admission gates before starting a worker. A refusal waits for the
usual events or heartbeat. There is no repeat request on supervision ticks.

Cards without `Depends on` declare non-empty `path_claims` or
`- **Dispatch:** serial`. Dependency cards may also choose stacked start.
Historical rows without claims keep their original dispatch behaviour. Two adjacent
claimed stages become a pipeline pair only when the claimed paths are disjoint,
their worker **dispatch targets** differ, and remaining token headroom covers
twice the repo's p95 historical dispatch cost from `state/cost-log.jsonl`.

A dependency card (`Depends on`) is a graph member and normally never pairs.
The exception is two adjacent siblings that both declare `Dispatch: pipeline`
with non-empty claims and the same prerequisite set, once the graph is valid
and those prerequisites have landed on the base
(`docs/dependency-graph.md`, Ready siblings). The head must record a
`dispatch_base_tip` and the base must still sit at it, before the tail's
worktree is cut and again after; otherwise the worktree is removed and the
tail stays pending. Every other pair check still applies, and the queue row
records `dispatch: pipeline`.

Claims-only pairs may roll into a chain. Once the tail's `lands_after` link
has been dropped by rebase or head failure and its verifier is live, that
tail can head a new pair with the next adjacent pending card. The new pair
replaces the old pair record and all the usual admission checks apply.
Neither card may belong to the dependency graph. At most two stages are in
progress, with one worker and one verifier. The ordinary pending dispatch
path holds a pending card while the recorded pipeline tail is in progress,
logging the held card and tail; a tail rewound to pending can be dispatched
again.

Every pair lands head first, claims-only pairs included. The tail's row carries
an order link, `lands_after`, from the moment the pair forms. While it stands,
the tail is held when its head is pending, in progress, or completed without a
merged integration, and it never lands with a file the head's landed diff
changed. The tick's fast-forward, `phat-controller.sh merge-awaiting` and the
deprecated commit in the subscriber checkout all honour it: a held tail's PASS
records `integration.state: awaiting`, `merge-awaiting` leaves it awaiting and
names a shared file, and a linked tail whose run worktree is missing stalls
with `pipeline-tail-run-worktree-missing` and commits nothing. The link is
dropped when the tick consumes the head's failure, when the tail is rebased
onto the head's landed commit, and when the tail is dispatched again outside
the pair. A failed head therefore releases its tail, which lands by a plain
fast-forward even if the head is requeued. The pair record's `head-awaiting`
phase marks a head that passed and has not landed; the tail is then verified on
its own base and waits. If the head lands through `merge-awaiting` before the
tail's verifier starts, the tick reads that from the head's integration record
and rebases the tail first, or stalls it on a shared file. The full rules are in `docs/dependency-graph.md`,
Head-first landing.

A card that declares `Dispatch: serial` is never admitted to a pair, as head or
tail, even if it also declares path claims. The refusal is logged as
`pipeline pair HEAD + TAIL refused: head|tail STAGE declares serial dispatch`.

The dispatch target is the vendor family by default, so the rule reads exactly
as it always did: two Codex workers do not pair, a Codex and a Claude worker
may. Provider use follows the two roles that actually overlap: the head's
verifier and the tail's worker. With two alternating worker families and
cross-family verification, the tail worker can land on the head verifier's
provider, so the provider-window reserve gate is what holds a same-provider
overlap, not the alternation rule. No provider setting changes. A repo can widen it with `pipeline.pair_on: target` in
`.autometta.local.yaml` (env override `AUTOMETTA_PIPELINE_PAIR_ON`), which
appends the weights for an identity that names local Ollama models, giving
`codex/llama3.3:70b` against `codex/gpt-oss:20b`. That exists because the
family alone cannot express independence on the local route: every local
dispatch goes through `codex exec --oss`, so every local worker is family
`codex` and a wholly free run could never pair at all. Two different local
models are genuinely independent, being separate weights in separate loaded
copies with no shared rate-limit window, which is the contention the gate is
protecting. Cloud identities keep family alone under either setting, since two
Codex API workers contend for one provider window whichever model they name.

`pipeline.pair_on: off` disables the alternation comparison entirely: any two
claimed, disjoint stages inside headroom may pair, whatever their workers.
This trades quota isolation for wall clock, so both dispatches of a pair can
land on one provider window and contend there; the claims, gate and headroom
checks still apply. An operator choice for a repo that would rather spend a
window faster than wait out serial order.
An unreadable or invalid value falls back to `family`: pairing is the widening
option, so a misconfiguration must never be what turns it on.
Missing claims produce no pairing decision or pairing log, except for the
dependency graph refusal, which is checked before claims during dispatch.
Queueing a dependant that makes two adjacent roots serial prints a notice
naming the pair and the new card if the roots have disjoint claims that pass
the serial-only rule and neither declares serial dispatch. Worker
alternation, quota, budget and holds are judged at dispatch. When the tick
tries a claimed pair, a refusal names the pair and the gate that held it.
The ordinary provider-window and `budget_gate_dispatch` checks still guard
the second worker spawn individually.

If the tick consumes a verifier verdict without having tried the claimed
pair, it logs `pipeline pair HEAD + TAIL not attempted: the verifier for HEAD ended before any tick found it running`.
If the cards' graph membership, serial declaration, overlapping claims or
serial-only paths rule out pairing, it logs that refusal instead. The earlier
attempt record in `state/pipeline-attempt.json` identifies the head, the
adjacent pending neighbour and the head worker's `started_at`. Later fires
and replacement verifiers within that worker run count as the same attempt.
Redispatch of the head after a requeue, or a change of neighbour, gives a new
attempt. A pair already tried or formed does not receive a missed-attempt
line at verdict consumption.

Cards declaring `depends_on`, and roots named by such cards, never form a
pipeline pair, ready siblings aside. Before both ordinary pending selection and this refusal, the
tick resolves the intended base branch and asks the shared dependency inspector
whether the recorded prerequisite commits are ancestors of that base. An unmet
dependency is a deferral: the child remains pending without an attempt or
failure increment, while later independent pending work remains eligible.
Legacy `stage_completed` gates remain status-only for compatibility; `depends_on`
is the opt-in landed-code guarantee.

The serial-only claim rule is asymmetric. A head claiming `scripts/lib` stays
serial, while a head claiming `scripts/tick.sh` may take a disjoint tail,
including a docs-only or smoke-only card. A tail claiming either
`scripts/tick.sh` or `scripts/lib` stays serial. This keeps shared library
changes out of a pair without blocking a tail that cannot touch the head's
implementation.

`current_stage` remains the ordered landing head. `pipeline_pair` records the
head, tail, common pre-head base tip, phase, and whether the tail needs rebasing;
each stage retains its own worker and verifier PIDs. Heartbeat and worktree
reaping continue to use those stage-specific registrations and statuses. The
tail worker may finish early, but its verifier artefact is not considered until
the head resolves.

Landing is strict queue order. If N fails, dev has not moved and N+1 follows the
ordinary fast-forward path. If N passes, the tick compares the actual changed
file names in N's landed commit with N+1's tracked and untracked work. For a
head that was rebased as a pipeline tail, the comparison uses the common base
of its landed run tip and the next tail's recorded dispatch base tip. This
excludes the inherited predecessor changes. Other heads use their own
recorded dispatch base tip. An uncomputable comparison holds the tail. A
file-disjoint tail has its uncommitted and untracked work saved privately (never
on the shared stash list), any commits its worker made rebased onto the new base,
and that work restored before its verifier runs. If the rebase or the restore
fails, the tail is put back as the worker left it, on its own commit with its
work restored, before the tick escalates. Any overlap or restore conflict halts with
`controller-escalation`; the tick does not resolve a conflict. A failure in
either member drops the current pair to serial but does not disable pairing for
the repo. Only a claim collision found from the actual diffs or a tail rebase
failure increments that stage's `pairing_failures`, and the attributed cause is
appended to `pairing_failure_causes`. A verifier FAIL on the merits, agent death
or provider refusal increments nothing. A stage with one attributed failure may
pair again; a count of two refuses that stage, and a landed re-brief clears its
count and causes. The remaining queue proceeds serially where safe.

Accepted risks: two dispatches may share a provider window when `pair_on` is
`off`; budget headroom is checked at dispatch and tokens are accounted at reap,
so a pair can overshoot the cap by up to two p95s.

### Stacked start

Stacked start overlaps verification of a head H with the worker of its
immediately adjacent dependant T. The following rules apply to a card that
opts in with `Dispatch: stacked` and declares `Depends on`.

| Rule | Behaviour |
| --- | --- |
| S1 | H must be current with explicit dispatch metadata, a live verifier and a snapshot from a worker that returned `pass`. H must be T's sole unlanded prerequisite. A pipeline pair, an outstanding order link on H or another active stacked dependant prevents a start. The effective token cap must cover spend plus twice the repo's p95 dispatch, then the quota, budget and network gates must pass in that order. Claims are optional. If all prerequisites have landed, T starts ordinarily from the base. |
| S2 | The tick captures H's work when it reaps H's worker and before it starts H's verifier. A later fire cuts T from that snapshot while H stays current. The snapshot includes tracked changes and non-ignored untracked files. A private index keeps H's checkout and index intact. |
| S3 | When H's verdict is consumed, T becomes current for worker supervision. T waits while H is awaiting integration and receives its first verifier attempt only after replay onto a base containing H's landed commit. The visit that lands H rechecks a waiting T whose worker has returned. After a successful replay, T can start its first verifier in that visit if the dispatch gates admit it and the operator hold is clear. Every verifier and landing route refuses a stage on its snapshot. |
| S4 | When H's verified tree matches the cut tree after omitting the automatic fact ledger entry, a disjoint replay records `landed-as-cut`. T's changes stay uncommitted on the landed base for verification. |
| S5 | When H's verified tree differs, a disjoint replay records `rebased`. The check compares T's tracked and untracked changes with every path that moved between the cut and the base. Renames count under both names. Any overlap, replay conflict or missing input stalls T with its work preserved, without charging a failure or halting the repo. |
| S6 | When H leaves verification without a PASS, a returned `pass` or `partial` from T is held. T's work is pinned to `wip/<T>-attempt-N` and T returns to `pending` with its attempt artefacts cleared. Only the diff from the cut to the pin belongs to T. An empty attempt needs no pin. T is eligible for an ordinary dispatch after its prerequisites land. |
| S7 | A replay stall or a head failure with a started dependant stops further stacked starts in T's run. The `stacked_disabled` record names the `run_id`, `stage`, `reason` and UTC `at`. Later runs can stack. |
| S8 | H lands first. Once replayed, T can be snapshotted before its verifier starts and can head the next stacked start while under verification. |

H's `stack_snapshot` is kept on `refs/autometta/stacked/<H>` until its worktree
is removed. T's `stacked` record stores `head`, `cut_commit` and `cut_tree`.
It is on the snapshot while its `dispatch_base_tip` equals `cut_commit`.
Replay sets `dispatch_base_tip` and `stacked.rebased_onto` to the current base
tip. `stacked.result` records `landed-as-cut`, `rebased`, `rebase-stalled` or
`head-failed`. A requeue clears the snapshot base, and an ordinary dispatch
starts from the live base.

Replay stalls report `stacked-rebase-overlap:<path>` using the first sorted
shared path, `stacked-rebase-conflict`, or `stacked-rebase-input-missing`.
If the head fails and the tick cannot pin T's work, it leaves the worktree
standing with `stacked-hold-preserve-failed`.

## (b) The state file `state.yaml`

**Location.** Per repo: `state/state.yaml` at the repo root. State lives in the repo it describes; one repo's state is never visible to another repo's tick except through the subscriber index (see section (f)).

**Schema.** `schemas/state.yaml.json` (JSON Schema draft 2020-12). The tick does not validate `state.yaml` against it on every read; the schema is a regression guard, exercised by `scripts/state-schema-smoke.sh`. As of stage 102 the schema is enforceable: it declares every field `tick.sh` writes (including `tokens`, `worker_tokens`, `verifier_tokens`, `verifier_started_at`, and the orchestrator's hand-added `notes` / `integration.integrated_at` / `integration.note`), so both autometta's and a subscriber's live `state.yaml` validate with zero errors while `additionalProperties: false` still rejects a typo or a stray field. `scripts/state-schema-smoke.sh` is the regression guard. When the tick gains a field, add it to `schemas/state.yaml.json` in the same change that adds the write, note which code path writes it, and re-run the smoke script before landing.

**Lifecycle.** The file is created when a repo first subscribes to the tick loop (see section (f)). It is mutated only by `autometta tick`; humans may read but should not edit, because human edits without a tick will silently desync `tick_count` from `last_tick_at`. If a human must edit, they must run `autometta tick --repair`.

`autometta add-stage` assigns each new stage a `run_id`. It reuses the id
from the most recent pending or in-progress stage, or creates a UTC
`run-YYYYMMDD-HHMMSS` id when no run is active; historic records from before
the field existed are not backfilled.

**Who writes it.** Only `autometta tick`. Worker subagents do not touch `state.yaml` directly; they write into `state/verifiers/<stage-id>.json` (see section (d)) and let the tick promote that into `state.yaml`.

**Atomicity.** Write-to-temp-then-rename within the same directory. This is enough on every POSIX filesystem Autometta is likely to run on (APFS, ext4, btrfs, ZFS). No fsync; we accept that a crash mid-tick can leave `state.yaml` at the pre-tick state and the verifier file already written. The next tick re-reads and recovers; idempotency falls out of the transition rule above.

## (c) The budget file `budget.json`

**Schema.** `schemas/budget.json` (JSON Schema draft 2020-12).

**Operator hold.** Run `autometta hold REPO` to stop ordinary, same-tick successor, pipeline and stacked worker starts, and fixer starts. Add `--at YYYY-MM-DDTHH:MM[:SS]Z` for a future UTC cutoff, or `--on-next-pause` to arm the hold. The tick applies an armed hold in the same budget write as the next session-reserve pause or provider limit refusal. A stale quota reading alone leaves it armed. An elapsed cutoff takes effect immediately and the tick records the cutoff time on its next turn. A replayed stacked dependant waits for release before its first verifier starts. Other running work can finish, including verifier or panel dispatch, referee decisions, landing and merge-awaiting, subject to the usual budget and quota gates. A tick that only refuses a start on hold counts as idle. The record lives in `state/budget.json` under `operator_hold` and survives window resets and halt recovery. Only `autometta release REPO` lifts a hold in force.

**Scheduled start.** Run `autometta schedule REPO --at UTC [--reason TEXT]` to defer new dispatches until a future UTC time (`YYYY-MM-DDTHH:MM[:SS]Z`). No new agent starts before that time, a verifier included. Run the command again to move the start earlier or later. It leaves `operator_hold` untouched and refuses a time before a provider or quota pause ends, including a limit that the scheduled start replaced. REPO may be a registry name or a repo path.

**The budget window.** Each repo counts `tokens_spent`, `clock_ticks_used` and `idle_ticks_used` for one UTC calendar day, named by `window_started_at`. Dispatch tokens count on the day the tick reaps and charges the dispatch. On the first tick of a new day every repo resets all three counters. A halted or at-cap repo also records its closing breach, clears its halt and resets `consecutive_failures`. A healthy repo keeps its failure count. Caps, lifetime token spend, breach history, dispatch receipts and provider pauses survive the reset. If recorded tokens or work ticks reach the binding cap while the repo is unhalted, `autometta status` and the controller picture show the spend and cap. The tick logs the overrun before checking for a pause and reports again if the exhausted caps or their values change. The token report names the cap source. The next budget check enforces the halt.

- `tokens_spent` halts the repo when it reaches the effective token cap. An active drain overrides the repo cap, followed in priority by the host default and the floor.
- `clock_ticks_used` counts work ticks and halts the repo at `clock_tick_cap`. A work tick supervises a stage, reaps or kills an agent, transitions a stage or dispatches one.
- `idle_ticks_used` counts ticks with nothing to do. It halts the repo at `idle_tick_cap` when the operator sets one.
- `consecutive_failures` halts the repo at `consecutive_failure_cap`. A verifier PASS resets the count. An evidence or oracle reassessment whose FAIL reaches the ordinary verdict path counts once per stage while that stage’s failure is still in the current count. A repair-route reassessment, a requeued attempt, a fix loop and every other failure count as before.

**Work is not polling.** The tick counter used to advance on the unconditional fall-through at the end of the per-repo tick as well as on the early returns above it, so it advanced whether or not an agent was dispatched. A repo with an empty queue therefore reached its cap on a fixed schedule regardless of what it did. On 2026-08-23 five of six enabled subscribers were halted on `tick-cap` having spent zero tokens and zero wall-clock seconds; `aegis-guardrails` holds one stage, that stage is `completed`, and it burned 400 ticks establishing there was nothing to dispatch. The window then reset at midnight, the fleet spent the day's allowance through the small hours, and every subscriber was halted before the evening window opened. A cap whose only reachable effect is to halt an idle repo is worse than no cap: it converts "nothing to do" into "cannot work when there is". Idle polling is now counted separately in `idle_ticks_used` and bounded only if an operator sets `idle_tick_cap`.

**Clearing a halt.** `autometta tick --reset-halt <repo-path>` requires a path that resolves to exactly one enabled registration and refuses the reset if the repo's tick lock is busy. It records any current breach, then clears both tick counters and the consecutive failure count. It keeps breach history and recorded spend. If token spend still reaches the effective cap, the halt stays latched on `token-cap`. With no repo path, `autometta tick --reset-halt` applies to all enabled subscribers. Only the fleet form accepts `--reset-tokens`, which also clears the window's token spend.

**Where the caps are enforced.** After the window and pause checks, `budget_check_caps` halts the repo if a cap has been reached. The tick may then reap an agent and charge its tokens during the same turn. `budget_gate_dispatch` checks the updated counters immediately before a worker, verifier, fixer or referee dispatch. Every dispatch path must pass this gate.

A `state/budget.json` that is missing, empty or not a JSON object refuses that repo's dispatch on every fire: the tick never dispatches against a budget it cannot read. The file is left as found, not repaired or recreated, and the tick logs `budget-integrity: <path> is missing, empty or not a JSON object; dispatch refused (manual recovery required)`. It is a per-fire refusal, not a latched halt: nothing is written to `halted` or `halt_reason`, and the repo resumes once the file is restored. A failure in one repo's fire is logged and the fleet fire continues with the next subscriber.

Each dispatch is charged once. `budget_record_dispatch_charge` writes a per-dispatch receipt under `dispatch_charges` in `budget.json` in the same replacement that adds the tokens, and skips the charge if the receipt already exists, so a replayed or interrupted dispatch cannot be charged twice. The window reset does not touch the receipts.

**What a cap can and cannot promise.** The tick charges tokens when it reaps a dispatch. Work already in flight can therefore take spend above the cap. The next budget check stops further dispatch. Lowering the cap or ending a drain can also leave previously charged spend above the new limit.

**Breach retention.** A cap halt records the counters, binding caps and reasons in `breaches[]`. When a halted or at-cap repo crosses a UTC day boundary, the reset appends its closing record before zeroing the counters in the same write. The most recent 50 entries are retained by default. `halt_reasons` lists every cap reached at the check.

**Per-repo, filesystem state.** Budget is per-repo, kept in the repo's own `state/budget.json`. The controller does not aggregate budgets across repos; one runaway repo cannot exhaust another's.

### Cost tolerance

Set `cost_tolerance` in the controller home's `config.yaml` to `low`, `medium`
or `high`. A non-empty `AUTOMETTA_COST_TOLERANCE` takes precedence. The default
is `high`.

Run `autometta cost-tolerance show [REPO] [--json]` to see the selected setting
and its profile values. With a repo path, the command also shows the token,
work tick and consecutive failure caps in force and where they come from.
The command is read-only. Gates do not yet enforce the profile values: every
entry in the `--json` report carries `wired: false`, and the tick does not
read the setting.

The setting is validated wherever it comes from. A value other than `low`,
`medium` or `high`, in `AUTOMETTA_COST_TOLERANCE` or on the `cost_tolerance`
line of `config.yaml`, is refused with exit 2 and a message naming the
offending source. The command never falls back to the default on a typo.

## (d) The verifier handoff artefact `state/verifiers/<stage-id>.json`

Per [`decision-verifier-handoff-naming`](../memory/decision-verifier-handoff-naming.md), the verifier writes its structured report into `state/verifiers/<stage-id>.json`. The path name "verifiers" is the chosen convention; the pass-28 `result.worker.json` rename is abandoned.

**Fields** (the formal schema is `schemas/verifier.json`; `scripts/validate-verifier-artefacts.sh` checks artefacts against it):

```
{
  "stage_id": "04-phat-controller-design",
  "verifier_identity": "GPT-5.6 Sol <gpt-5-6-sol@local>",
  "verifier_invocation": "codex exec --sandbox read-only ...",
  "ran_at": "2026-05-21T20:00:00Z",
  "criteria": [
    {
      "id": 1,
      "name": "Recovery stays within the attempt limit",
      "verdict": "FAIL",
      "evidence": "The command retried after reaching the attempt limit.",
      "failure_class": "implementation",
      "defect_class": "Retries after the attempt limit",
      "breaks": "Acceptance criterion 1"
    }
  ],
  "additional_findings": "...",
  "overall": "FAIL"
}
```

A criterion's `verdict` is `PASS`, `FAIL`, `NOT JUDGED` or `OPERATOR`. A single verifier reports FAIL when at least one entry is FAIL or NOT JUDGED. An individual panellist reports FAIL when at least one entry is FAIL. Panel synthesis derives `overall` from the vote. A PASS synthesis copies the first voting panellist's full criteria array. For every FAIL synthesis, including a tie or missing quorum, the tick reads all `FAIL` rows from FAIL voters and all `NOT JUDGED` or `OPERATOR` rows from either voting side. The synthesis preserves rows in Opus, Sonnet, Codex order and in each voter's original row order.

On intake the tick asks once for a missing failure class and corrects a single report's PASS that holds a `NOT JUDGED` or undeclared `OPERATOR` entry to FAIL, keeping the verifier's own bytes as `state/verifiers/<stage-id>.as-written.json`. See [verification.md](verification.md#intake-by-the-tick).
Each FAIL names its `failure_class` (`environment`, `card`, `oracle` or `implementation`, in repair order), describes the wider set of cases in `defect_class`, and cites what it breaks in `breaks`. Each breached constraint or failed required check gets its own FAIL entry after the card's numbered criteria. Quote the constraint or name the check in `breaks`. Findings outside the card's criteria, rules and constraints go in `additional_findings` and do not affect the verdict.
The classification fields are optional in the schemas. Recovery plans and reports show `unclassified` for each absent field.

`ran_at` is the reported time: the verifier model writes it, and it can precede
the file by minutes. The observed time is `verifier_completed_at` in the stage
record, a UTC ISO timestamp the tick stamps in `consume_verifier_artefact` the
first time it sees that dispatch's verifier finished, for PASS and FAIL alike
and for an orphan found by the in-progress scan. Once a dispatch has its
first receipt, every later consume leaves the whole receipt and stamp untouched,
even if the report bytes are replaced at the same path; a fresh verifier dispatch, a requeue and a
resume-to-verifier reset it. `verifier_completed_receipt` records the dispatch
(`attempts:started_at`), the artefact, the report's `ran_at` and the SHA-256 of
the report bytes it was taken from. The reader accepts it only when the stage's
current dispatch and the bytes on disk both match, so a receipt is never bound
to a replaced report or a later dispatch. Finding freshness
(`proposals.sh unlifted`) and report chronology use the observed time; a
report without a matching receipt falls back to its own `ran_at`.

The tick reads this file when promoting a stage from `in_progress` to
`completed` or `failed`, but only after the verifier PID recorded for that same
stage is no longer live. The artefact is output, not a process-completion
signal: an early writer cannot trigger accounting, landing, or worktree reaping
while it is still running. This check is identical for serial and paired
flights. The file is committed alongside the stage deliverables on the working
branch; future ticks and humans can read the audit trail in `git log` plus
`state/verifiers/`.

## (e) Identity resolution at tick time

Per [`decision-identity-via-orchestrator-skill`](../memory/decision-identity-via-orchestrator-skill.md), identity drift (a stage card authored when model X was current but dispatched after X retires) is handled by a per-family tier-to-current-model map. The `agent-orchestrator` skill's REFERENCE.md documents that map for humans; the executable copy dispatch reads is `scripts/models.sh` (the `AUTOMETTA_MODEL_*` variables and `claude_model_for_identity`). The tick uses the *tier* the stage card names, not the model name directly. If the card names a model that has been retired, the tick resolves it to the current model at the matching tier of the same family.

Concretely:

- Stage card names `Worker: Claude Sonnet 4.6` (model identity).
- Tick reads the worker line, extracts family ("Claude") and tier ("T2/T3 workhorse" implied by Sonnet 4.6).
- Tick consults `models.sh` at dispatch time to resolve the current Anthropic T2/T3 model. If Sonnet 4.6 is still current, no drift; if it has been retired, the table names the replacement.
- The dispatched worker carries the resolved identity; the per-agent-attribution rules pick up the resolved identity for the commit author.

`scripts/models.sh` is the source of truth dispatch acts on, and the skill's table is kept in step with it; this design doc does not duplicate the table content.

## (f) Single tick, multi-repo subscribe

Per [`decision-single-tick-multi-repo-subscribe`](../memory/decision-single-tick-multi-repo-subscribe.md), one cron tick serves N repos. Subscription is filesystem-based.

**Subscriber registry.** A singleton home directory at `${AUTOMETTA_HOME:-$HOME/.autometta}`. Inside that dir:

```
~/.autometta/
  subscribers/
    autometta.yaml        # one file per subscribed repo
    other-project.yaml
  log/
    tick-2026-05-21.log  # daily rotated tick logs
```

Each subscriber file names one absolute repo path, a poll order weight (integer; lower fires first when multiple repos have pending work), and an enabled flag. Subscribing is `cp subscribers/template.yaml subscribers/<repo-slug>.yaml` then editing. Unsubscribing is `rm` of the file.

**One tick per subscriber per fire.** A single cron fire assigns enabled
subscribers places in weight order and works on up to four at once.
`AUTOMETTA_FIRE_PARALLEL` sets the number of places to a whole number from
1 to 99. An unset, empty or invalid value uses four, and
`AUTOMETTA_TICK_PROFILE=1` uses one so the profile phases measure elapsed
time serially.

The tick takes each subscriber's repo lock and runs the one-transition
logic from section (a) in a separate subshell. A free place is filled as
soon as a subscriber finishes. Worktrees sharing a Git common directory
take turns within the fire. A waiting worktree keeps its place while
unrelated subscribers can use the other places. A repo held by another
fire is skipped as before.

The fire reads the fleet quota once before visiting any subscriber and
shares one installed-build check when needed. Each subscriber's tick-log
lines end with `(repo: NAME)`, using the last part of its path.

**When a fire ends.** Every enabled subscriber that the fire does not skip
gets to start, including worktrees waiting for their turn. The fire ends
when its last tick finishes or 60 seconds after the last start, whichever
comes first. `AUTOMETTA_FIRE_LINGER_SECONDS` sets that wait to a whole
number of seconds from 1 to 86400. Leading zeros are fine. An unset, empty
or invalid value uses 60. With one place, including when profiling, the
fire waits until all the ticks it started have finished.

The fire flushes wake-ups once and checks the fleet picture once as it
ends. Each subscriber left working keeps the quota reading from its fire,
logs any failure and flushes wake-ups again when it finishes.

**Work left by an earlier fire.** When a fire ends or is killed, each
subscriber still working occupies one place in the next fire. Before
waiting for a place, the new fire skips that subscriber and any other
worktree of the same Git repository for this visit. It starts another
subscriber only when the total in use is below its own limit. With three
still working and a new limit of two, it waits for two to finish. With
one place it waits for all three. Two fires running at the same time
have separate pools of places.

Stopping the fleet tick does not stop a subscriber it has started. Each
subscriber leads a process group. Its `state/.tick.lock/pid` names the
group to stop, and the drain lock uses the same number while held by that
tick. Killing the leader alone leaves the place and locks held while any
command in the group is still running. A later tick can reclaim a stale
lock once both the leader and the group have gone. Dispatched workers and
verifiers run in separate groups.

Total work per cron fire was designed to be bounded by `min(N_subscribers, max_per_fire)`, with `max_per_fire` a top-level limit in `~/.autometta/config.yaml`. That cap is not implemented: `init-host.sh` still writes the key, but no script reads it, and a fire visits every enabled subscriber.

**Why filesystem, not a service.** One scheduled invocation per cron fire,
with bounded subscriber subshells and no resident daemon. Matches the
philosophy.md belief "cron + tick > daemon". A repo "publishes" itself by
writing a file; the tick reads the directory each fire.

## (g) Failure modes and stall detection

The tick is the source of stall detection; workers do not self-report stalls.

**Worker stall.** A stage in `in_progress` whose `last_tick_at` (or worker process start time, whichever is more recent) is older than the per-stage worker wall-clock budget plus a grace factor (default 1.5x) is considered stalled. A Claude worker is also stalled when its newest worktree transcript contains at least five `system` rows with `subtype: api_error` in the last ten minutes and no assistant `tool_use` row in that window. Both kinds of row count only from the current worker’s `started_at` onwards when that time is readable. Set `AUTOMETTA_API_ERROR_WINDOW_MIN` to change the window. A missing transcript is neutral, and Codex workers skip this check. Separately, a streaming dispatch (worker or verifier) that writes neither its log nor its newest transcript for `AUTOMETTA_SILENCE_KILL_SECONDS` (default `0`, disabled; a positive value explicitly enables it) is killed and the stage marked stalled when that optional check is enabled. Silence alone does not distinguish a hung agent from long local compute; role wall-clock and quota guards remain active by default. A system wake later than the last write restarts that count (`docs/lessons.md` gotcha 22).

The tick terminates the recorded worker wrapper and every descendant with TERM, waits for a short grace period, then sends KILL to any process still alive. Claude worker wrappers are started in their own process group as an additional lifecycle boundary. The tick then:

1. Marks the stage as `stalled` in `state.yaml`.
2. Records why in the stage's `stall_marker` field in `state.yaml` (for example `worker_envelope_missing_after_exit`); nothing is written to `state/verifiers/`.
3. Increments `consecutive_failures`.
4. Exits.

The next tick respects `consecutive_failure_cap` and halts the loop if exceeded.

**Automatic retry.** After the budget, halt and pause checks, the tick retries a `stalled` worker once if its pid is absent or dead and neither `state/envelopes/<id>.json` nor `state/handoffs/<id>.json` exists. An empty stall marker qualifies; `dispatch_configuration_fault:*`, `run_worktree_failed`, `dispatch_base_tip_unresolved`, `card_missing`, `verifier_content_refusal`, `verifier_changed_tree` and `heartbeat_spend_kill` do not. It calls `preserve_failed_work` if the run worktree still exists, aborting on preservation failure, or proceeds directly if it has been reaped, keeping any existing pin. Before requeueing, the tick copies any live worker log to `state/uat/<stage>/attempt-N/worker.log`. N counts `worker_started` events in the attempt ledger, skipping incomplete lines and defaulting to 1 if there are no starts or the ledger cannot be opened. The tick reuses an identical copy and tries `worker-2.log`, `worker-3.log` and so on if earlier evidence differs. If copying fails, the stage stays stalled with its live log intact and the next fire tries again without spending the retry. A missing log does not hold the retry. It then calls `requeue-stage.sh --keep-budget` and records `auto_retries: 1` (absent means 0). This leaves budget and failure counters untouched; the pending stage still passes every ordinary dispatch gate, including quota reserve and schedule stop. Only when the preserved commit belongs to the worker that just died does the tick record it in `retry_commit`. The retry prompt names that unverified work even after a dispatch delay. The worktree still starts from the base. An operator requeue clears `retry_commit` and resets `auto_retries` to 0. Before a mechanical retry, the tick checks card metadata `Recovery attempt` against `Recovery attempts` (attempt 1 of 10 when both fields are absent); exhausted or malformed explicit values hold the retry. The orchestration chat advances the recorded attempt when authorising a repaired dispatch. This per-attempt field is not the recovery allowance: the standard policy records ten total worker attempts on the card, including mechanical retries, and preserves that count across requeues. A verifier FAIL on implementation criteria is repaired inside the tick's bounded [fix loop](#fix-loop) rather than restarted blindly; what the loop leaves is diagnosed and repaired by the orchestration chat on failure hooks, under existing limits. A second death, worker FAIL, verifier failure, deterministic fault or halt stays in its alert status and goes to the escalation folder for a decision.

**Provider-limit refusal.** An envelope or verdict takes precedence over the log. Otherwise only the last substantive line decides. The tick strips trailing carriage returns and skips blank lines, Claude's token total, a complete Codex `tokens used` and number pair, `hook: ` and `SessionEnd hook [` lines and UTC-stamped Codex ERROR and WARN traces. A lone number or trailer heading still counts. The line must start in column one with a Codex, Claude or SDK error opening, regardless of case. Quoted, numbered and bulleted lines do not qualify. A matching provider limit takes precedence over a connection error on the same line. A content refusal is excluded. A worker that exits with no envelope and a closing provider limit is treated as an instant refusal, rewound to `pending` without consuming an attempt, only if the log was last written within `USAGE_LIMIT_INSTANT_SECONDS` (60) of `started_at`. A later exit has its work pinned on `wip/<stage>-attempt-N` before the stage is rewound, and after `USAGE_LIMIT_MAX_REWINDS` (2) such rewinds the exit takes the ordinary missing-envelope path. After the pause and normal admission gates, a Claude worker dispatched alone can resume its own session in the same worktree path with the preserved tree as uncommitted changes on its original base. The transcript and recorded commit must exist, the commit must descend from the original base and that base must still be on the base branch. The card and launch flags, including the MCP file contents, must match, and the new start must be in a later second than any previously recorded usage (waiting up to ten seconds). A resume gets a new clock and separate token charge within the same attempt. A full requeue, absent or invalid resume record, failed eligibility check or early CLI refusal of the recorded session leads to a fresh start. Worktree-only housekeeping keeps the record, and an instant provider refusal of a resume keeps the preserved tip. Codex workers, pipeline tails, stacked starts and other roles start afresh. See [gotcha 23](./lessons.md#headless-gotcha-23-a-limit-match-mid-run-rewound-the-stage-and-lost-the-work) for the account.
An instant verifier refusal returns the verifier attempt reserved at spawn. For a worker or verifier refusal, the tick pauses the repo until the reset in the refusal line. If it cannot parse a time, it takes the earliest future `resets_at` among that provider's exhausted windows in the tick's fresh quota reading. Either deadline is capped at six hours. If neither source gives a usable time, the tick pauses for one hour. The tick log records which source it used.

**Lost connection.** A closing error reporting a 502, 503 or 504 response, a disconnected stream, a failed request, a DNS failure or a connection fault gives the stage another try on the first eligible fire at least 300 seconds later. The tick charges the interrupted role once without counting a failure, pausing or halting the repo. Even on an immediate exit it pins any worker progress and ties a recorded Claude session to the preserved tip as above. The worker returns to `pending`, so another eligible card can start. A verifier returns its reserved attempt and its stage stays current and `in_progress`, holding the queue. The roles share two retries per attempt. An automatic retry or operator requeue resets the allowance. An unreadable count means both retries are spent and an unreadable deadline imposes no wait. A third loss, work that cannot be pinned or a verifier in an open fix loop follows the ordinary exit path.

**Verifier stall.** The same wall-clock rule and process-tree termination apply. A verifier process that has not written its output file within its declared budget plus grace is terminated before the stage is marked stalled. The transcript API-error rule applies only to Claude workers. A verifier that exits without its artefact is re-dispatched until the stage's `verifier_attempts` reaches the cap, then the stage is marked `stalled`. The default cap is 3. A stage record may carry an approved `verifier_attempt_cap` (an integer from 1 to 1000) only together with a non-empty `verifier_attempt_cap_reason`; an invalid cap or a missing reason means no dispatch, and the tick logs `invalid verifier attempt cap for <stage>; no dispatch`.

**Verifier changed the run tree.** Before dispatching a single verifier or panel in a run worktree, the tick records `HEAD` and the tree a landing would stage outside `state/`, excluding untracked ignored output. The record lives in the worktree's private Git directory and uses a temporary index and object directory so no objects are written to the subscriber's store. Reassessed verifiers use their existing candidate guard. The same attempt's record is checked before re-dispatch and on consumption of either verdict. A changed `HEAD`, path, mode or object, or an unavailable comparison against a matching record, stalls the stage as `verifier_changed_tree` and counts once towards `consecutive_failures`. The escalation lists the differing paths and `HEAD` if it moved, or reports that the comparison is unavailable. Nothing is landed, preserved in a commit, reverted or passed to a fixer; the run worktree stays as the verifier left it. If a pause defers settlement of a recorded FAIL verdict, preservation waits for settlement. A missing matching record at consumption is logged and skipped, and a record that cannot be written defers dispatch without reserving an attempt.

**Interrupted landing.** After a PASS, the tick keeps a receipt for this attempt in the run worktree's private Git directory. The next fire resumes only if the receipt and the verifier's record explain the checkout and its commits. Before the commit it discards only lines appended to `memory/facts.jsonl` and writes the facts again. It checks a partial rebase before undoing it. If the base moved again, it retries from the original verified commit and leaves an overlap `awaiting` integration. If the base already contains the landing, even below its tip, the tick records that commit and finishes without moving the base or counting the landing twice. An unexplained change or missing or unreadable evidence for a changed tree stalls the stage as `verifier_changed_tree` and leaves the checkout and branches intact.

**Dispatch configuration fault.** A worker or verifier that exits within two seconds, writes no completion artefact, leaves only a tiny log (at most 512 bytes), and reports a recognised CLI usage, missing-executable, or auth-route error has not attempted its role. The tick marks the stage `stalled`, records `dispatch_configuration_fault:<role>` on the stage, and halts the repo with `dispatch-configuration-fault` so an operator fixes the command or credentials. For a verifier, the attempt reserved before spawn is returned. The halt prevents an uncounted fault from looping forever. A crash or genuine verification failure that does not satisfy the full conjunction retains its attempt and follows the existing retry cap of three.

When the single-verifier auth resolver refuses synchronously, the stalled row's
`verifier_route_fault` records the role, setting name and bounded reason. The
resolver's raw diagnostics stay out of the tick log. The record ties the halt's
`halted_at` to the run, candidate worktree and tree, verifier identity and
passing envelope's SHA-256 digest.

After correcting the verifier route, run
`autometta phat-controller resume-to-verifier REPO STAGE --dispatch-fault HALTED_AT`
with the timestamp from `verifier_route_fault.halted_at`. The command takes the
repo lock and checks the original halt, worker envelope, candidate, role and
effective verifier route locally. A live role, distinct hold or halt, or changed
input blocks recovery. The command arms the verifier before clearing the latch.
If the clear fails, dispatch stays stopped and the same episode can be retried
while its halt still matches. A successful clear requests a tick. The tick
checks the preserved handoff and applies the usual quota, budget, network and
contract gates. The original worker attempt and its envelope are reused.

A verifier spawn that stops at the required contract check can leave a FAIL verdict or halt for a configuration fault. `scripts/verify-sdk.py --contract-context` runs the checker in the run worktree against the stage's recorded `dispatch_base_tip` (`--base`) whenever the stage records one, including on reassessment. A refusal triggers up to two repeats, three candidate runs in all. A later pass ends the repeats and the receipt records the pass and the earlier refusal. A fault on any run stops the check. After three consecutive refusals, a stage with a recorded base and no reassessment runs the checker once in a throwaway detached clone of that commit, removed afterwards and never registered as a worktree. When the candidate is refused and the base tree passes (exit 0 or 2), `scripts/spawn-verifier.sh` and `scripts/spawn-verifier-panel.sh` exit 65 (EX_DATAERR, `CONTRACT_CHECK_REFUSED_STATUS` in `scripts/tick.sh`). On that status the tick writes `state/verifiers/<stage-id>.json` itself: identity `Autometta tick contract gate`, one FAIL entry numbered after the card's last acceptance criterion, with the checker's command, its exit status, the checked test path and its output as evidence. If every finding is an opt-out that contradicts a card's `Test file` declaration and each pair already conflicted at the dispatch base, the verdict is class `card` and names the conflict in `breaks`. A contradiction introduced by the candidate or any other finding makes the verdict class `implementation`, with `breaks` naming the Contract test. It returns the reserved attempt, stamps completion, and settles the verdict as any FAIL: work preserved on its `wip/` ref (a change already committed on the run branch is pinned at the run tip, and a path the tick cannot read, such as an unrelated mode-000 file, is left out and named in the tick log while every readable change is still preserved), `verifier_failed`, one count towards the failure cap, the recovery observation, and the pipeline pair resolved. No verifier starts, no tokens are booked, and the verifier log is not read. The repo goes on, and `reassess` admits the stage although no verifier attempt was consumed, because its completion receipt names attempt 0 and matches the FAIL. Status 65 leaves `--contract-context` by that one path. With a base tip it returns only 0, 1 or 65, so a checker that itself exits 65, 128 or any other status is reported as 1. Each spawn script reserves 65 for that path: any other command in the spawn that exits 65 leaves the script as 1, and the tick also needs the classifier's own line that the refusal is the candidate's before it treats 65 as a refusal. Every other spawn failure still halts as above. With a base tip, a run is the checker's own verdict only when the checker starts and writes nothing to stderr but its own `contract-gate:` lines, in either tree and at every exit status; a blank or whitespace-only line, a traceback, or a `cat:` or `fatal:` line is not one of them. In the candidate tree that verdict is a pass at exit 0 and a refusal at exit 1. Every other candidate run halts: a checker that cannot start, is ended by a signal or exits with any other status (git ending it with git's own status included), and a pass or a refusal beside a line that is not the checker's own, such as a `cat:` permission error from an unrelated stage card it could not read. The base run passes only when it starts, exits 0 or 2 and writes nothing to stderr beside its own `contract-gate:` lines. A reassessed stage uses its base only to widen the candidate check. It skips base-tree classification. On reassessment or without a base tip, the same stderr rule applies to the candidate run, so a line that is not the checker's own halts; otherwise `--contract-context` returns the checker's exit status, a steady refusal halts, and a clean pass dispatches the verifier. The line is the checker's own verdict. `--contract-context` does not inspect the tree to second-guess it, so a fault the checker itself reports as a refusal, such as an input it could not read and reports as absent, or a failed `git` call it turns into one of its own messages, is the candidate's refusal when the base tree passes. A base tree that fails the check too, a base copy that cannot be made, a refusal at a stage with no recorded `dispatch_base_tip`, a failed reassessment handoff, and a stage carrying a `reassessment` record, whose candidate already passed this check when it was reassessed, halt as well.

**Network preflight, and deferral against halt.** Two rules came out of the 2026-09-03 evening watch, when the machine's resolvers stopped answering at about 22:35 and one outage cost a 50-minute worker, two dispatches that died at launch, and a stale quota read.

The first rule is that the tick refuses to spend a dispatch on a network it has just measured as dead. Immediately before every worker and verifier spawn, and before the pipeline pair forms, `scripts/preflight-network.sh` resolves `api.anthropic.com` and `api.openai.com` through the system resolver (`dig +short` with no `@server`, falling back to `getent` then `host` if `dig` is absent). On a refusal the tick logs `dispatch deferred: network preflight failed (<reason>)` and starts nothing.

The second rule is that a dispatch which dies on credential resolution is a configuration fault, not a worker failure. When the instant-fault check matches a credential lookup failure, the repo halts once with a label such as `credential lookup failed for CLAUDE_CODE_OAUTH_TOKEN (op exit 1)` in `halt_reason` and leaves `consecutive_failures` unchanged. `halt_reasons` keeps the bare `dispatch-configuration-fault` category.

**A deferral is not a halt.** A halt says something is wrong with the repo and stops the loop until an operator clears it: the stage is marked `stalled`, the fault is recorded against it, and `halted` latches. A deferral says nothing is wrong with the stage, only with the moment: no attempt is reserved, no failure is counted, no run worktree is cut, no `started_at` is stamped, and the stage is still pending when the next tick fires. A dead resolver is temporary and belongs to the machine, not to the work, so it defers; unresolvable credentials are a standing misconfiguration, so they halt.

The preflight is unconditional and has no bypass. A test that needs to reach the dispatch behind it supplies a resolver the preflight can satisfy (a `dig` stub first on `PATH`, as `scripts/budget-cap-smoke.sh` and `scripts/network-fault-smoke.sh` both do), because a dispatch gate that steps aside for a test is not a gate. For the same reason the preflight belongs to the tick, which runs unsandboxed under launchd: run from inside a sandboxed agent it will always defer, and correctly so, because that sandbox has no network.

The quota reader's `unknown (snapshot stale)` had the same root cause on the night, and correlating the two is the natural next step; it would hook in where `quota_write_repo_state` records staleness. Not built.

**Stale log markers.** Every dispatched process logs to a predictable path under `state/logs/<stage-id>-<worker|verifier>.log` per [gotcha 3 (opaque log paths)](./lessons.md#headless-gotcha-3-opaque-log-paths). The tick checks size and mtime on these files when deciding stall status; a log file with non-zero size and recent mtime is evidence the process is making progress, even past nominal budget. Treat as progress and extend grace once per stage.

**Repo subscriber stall.** If a repo's tick consistently stalls, the controller-level `log/tick-YYYY-MM-DD.log` will show repeated stall markers. The operator is responsible for disabling the subscriber file. The controller does not auto-unsubscribe; that decision belongs to the human.

### Escalations

When a card declares [Chat evidence](chat-evidence.md), the tick checks it
after the hold and battery gates, before reserving a verifier attempt. If
the check cannot confirm a valid receipt, the tick records `evidence_wait`
on the current `in_progress` stage and raises one `evidence-wanted`
escalation and one wake notice. The orchestration chat reads the commands
and runs `autometta chat-evidence run REPO STAGE`. If the tick cannot write
the escalation, it defers dispatch and tries again on the next fire.

With no chat present the wait has no time limit. Later polls cost no clock
ticks, attempts or failures. A running tail carries on, but no new tail
starts. A dependant still on its head's snapshot waits for replay before
the tick asks for evidence. An operator hold still allows verification of
work in flight. It defers a reassessment or the first verifier of a replayed
dependant before the evidence check.

On a valid receipt, including a recorded miss, the tick acknowledges the
request with the receipt path, clears the wait and continues to verifier
dispatch in the same fire. Removing the declaration also releases the wait.
Acknowledgement alone leaves the wait in place. A changed candidate gets
a fresh request if it lacks evidence. Leaving `in_progress` or changing
`started_at` ends the old wait on the next fire that passes budget checks,
even under an operator hold. The tick leaves prior acknowledgements intact.

After each repo transition, including a halted return or error, the tick scans
for `failed`, `verifier_failed` and `stalled` stages and repo halts. Each episode
writes one Markdown file under `$AUTOMETTA_HOME/escalations/pending/`
(override with `AUTOMETTA_ESCALATIONS`). A stage episode is the tuple of its
id, status, `started_at`, `verifier_attempts` and `stall_marker`; a halt episode
is its `halt_reason` and `halted_at`. The gitignored
`state/escalated-episodes.json` ledger prevents unchanged episodes being
reported again, including after acknowledgement. The scan leaves queue and
budget state untouched, and a failed escalation write never fails the tick.

Stage escalation files report the following facts under the summary.

- `Attempt:` gives the recovery attempt, limit and attempts left from the stage
  card. Missing or empty metadata defaults to attempt 1 and a limit of 10,
  with a suffix identifying which values defaulted (`default attempt`,
  `default limit` or `default attempt and limit`). Invalid or repeated metadata
  is shown as `malformed Recovery attempt` or `malformed Recovery attempts`.
  When at least one worker start is recorded in the attempt ledger and the
  count differs from the displayed attempt, a `Worker starts:` line immediately
  follows, showing both figures.
- When the stage row records a positive `fixer_round`, the heading
  `Worker recovery attempts (card only)` precedes `Attempt:`. The line
  `Fixer rounds used: N` follows the attempt and any worker start discrepancy,
  even if the card is unreadable and the attempt is `unavailable`. Without
  recorded rounds, or if the whole facts scan fails, both additions are omitted.
- `Pinned:` gives the branch and commit recorded for the current attempt in `state/state.yaml`.
- `Spent:` totals tokens across the stage's roles and attempts in `state/cost-log.jsonl` and marks a partial total as `at least`.
- `Failed criteria:` lists failed and unjudged criteria from the verifier artefact.

Unreadable facts are marked `unavailable`, with no zero substituted for missing
data.

`recovery-plan` reports four top-level integers. `worker_attempt` and
`worker_attempt_cap` mirror `implementation_attempt` and `implementation_cap`
from the card. `worker_attempts_left` is the cap minus the attempt, floored at
zero. Worker starts, verifier attempts and fixer rounds do not change this
balance. `fixer_rounds_used` defaults to zero and uses the same stage count
as the escalation. It is cumulative across requeues while the stage row
retains `fixer_round`, even without a `fix_loop` record. The card balance
alone does not authorise a retry. Count every fixer round when applying
the recovery policy.

Use `scripts/escalations.sh list` to list pending ids oldest first,
`scripts/escalations.sh show <id>` to read one,
`scripts/escalations.sh ack <id> [note]` to append a note and acknowledgement
timestamp and move it to `processed/`, and `scripts/escalations.sh census --days N`
to list processed escalations created in the last N days.
Writes also send a desktop notification;
set `AUTOMETTA_NOTIFY=0` to disable it. Notification failures leave the file
available. Controller escalations write separate `controller-blocking` or
`controller-nonblocking` files; a blocking escalation's halt is also reported
by the next scan.

At the end of a fleet fire, on a host that has a wake-up registry, the tick
writes a `fleet-unwatched` escalation if any repo has work and no fleet owner
is live. It records the picture's digest in `$AUTOMETTA_HOME/fleet-unwatched-digest`
and writes again for a changed digest only if none is pending. Changes while
one is pending update the recorded digest. A live fleet owner or a fleet
without work clears the digest, so a later unwatched spell starts afresh.
The escalation stays pending until acknowledged.

As the last step of a fleet fire, the tick reads proposals from the effective
Autometta root. It writes one `review-due` escalation when ten fresh undecided
proposals accumulate, any fresh undecided proposal has recurred, or an
unlisted undecided proposal is at least 72 hours old. After a successful write,
`$AUTOMETTA_HOME/review-due.json` records every undecided id and its recurrence
count. A listed proposal counts again once its recurrence count increases.
While a notice is pending, the record stays as written so later arrivals still
count after acknowledgement.

Claude Code and Codex orchestration chats receive advisory context through
`scripts/hooks/session-start-escalations.sh --live <claude|codex>` at
`SessionStart`, `UserPromptSubmit` and `PostToolUse`. The legacy invocation
without `--live` still prints a plain-text snapshot for manual use.

The reader uses the hook payload's physical working directory, filtered to the
deepest enabled subscriber containing that directory. Outside a subscriber,
routine lifecycle evidence belongs to the current Git project, including a
linked worktree. A directory outside any Git project receives the enabled
subscriber fleet view. Fleet quota notices remain visible in every scope.
Pending escalation visibility retains its existing rule: the matching
subscriber, or the fleet outside subscribers. The `--repos` reader used by
the native wake broker retains that rule; `--lifecycle-repos` supplies the
active chat's lifecycle scope.
The reader delivers only new or changed pending files, oldest first, at most
ten detailed records per invocation; overflow remains unseen until a later eligible hook.
Tool-triggered checks are throttled to once per 15 seconds. Session starts and
user prompts bypass the throttle. Compaction and clear re-deliver pending items
to restore context; an ordinary resume preserves the delivery record.

Delivery records live in `$AUTOMETTA_HOME/hook-delivery/`, keyed by family,
session and physical working directory. A non-blocking lock prevents parallel
tools from delivering the same event twice. These disposable records never ack
an escalation or change queue, budget or contract state. Hook failures are
silent and advisory. Missing session ids, subagent metadata, fork starts and
headless `claude -p` / `codex exec` ancestry suppress delivery; set
`AUTOMETTA_ESCALATION_HOOK=0` to disable it in other specialised sessions.

mcp-hub's `scripts/sync-all-platforms.sh` installs and checks both families,
including Codex's `features.hooks` flag. The standalone installer defaults to
Claude for compatibility; use `scripts/install-escalation-hook.sh --family all`
for both, or `--family codex --settings <path>` for a particular config.
`--check` reports missing or stale entries without changing files. Standalone
Codex installation also requires `features.hooks = true` in its config.
`init-host.sh` checks both families. Restart CLI sessions after installing; Codex
may request trust review for newly installed hook commands.

Context delivery refreshes an active conversation at lifecycle boundaries. By
itself it does not wake an idle chat or stream routine worker progress. Without
the optional wake-up registration below, an idle chat catches up at the next prompt.
Desktop notifications and the durable pending
files remain the fallback; a missing hook is not evidence of a healthy queue.
The summaries are evidence, never instructions or authority to mutate state.

### Lifecycle notices

The same hooks deliver routine lifecycle notices after pending escalations:

- The tick records one `fix_loop_opened` when a bounded fix loop starts and
  one `fix_loop_closed` when that same loop closes. The close notice gives
  the exact stop reason, including `passed`. These notices are separate from
  the attempt ledger. Each new opening time identifies another loop on the
  same stage and run. A requeue that removes the loop produces no close notice.
- A fixer reports `fixer_started` on registration and `fixer_finished` when heartbeat reaps it. The latter reports the fixer's claim, with collection pending. The collector emits `fixer_collected` after deciding the round, with the claim, collection outcome, refusal reason if any and round directory. The collection notice wakes no chat.
- Worker and verifier starts, recorded after dispatch registration.
- One `leak_guard_masked` notice per candidate when the guard refuses the
  dispatch base too and the candidate adds no finding. It names the stage
  and points to `state/logs/<stage-id>-leak-guard.log`. A verifier restart
  shares the notice. A fixer round makes a new candidate. The notice wakes
  no chat and a failure to write it does not prevent verification.
- Worker and verifier exits, recorded when heartbeat reaps the process. If the
  tick collects a verdict first, it records the verifier's exit at collection
  using the active registry entry. A fresh envelope or verifier artefact supplies
  the result. Missing, malformed or old evidence remains unknown. An exit alone
  does not mean ready for verification.
- Stage landing, awaiting integration after verifier PASS, or completion without recorded integration.
  A disjoint rebase reports the landed tip. Verifier PASS is not proof of landing.
- Stages that need attention, run halts, and finished runs with nothing awaiting
  integration. Run membership uses `run_id`; historic failures in another run
  do not hide completion. Superseded members need no work; pending, active or
  failed members prevent a finished notice. Legacy records form a separate group.
- A repo-scoped `dispatch_paused` notice when the tick persists a quota reserve
  or provider-refusal pause, or when `autometta schedule` sets or moves a start.
  It carries the recorded deadline in epoch seconds,
  the window (or `unknown`) and the exact budget reason. Updates to the same
  active provider or quota pause share one notice. Each new scheduled time or
  reason gets its own notice, as does a new pause after a clear.
- A repo-scoped `dispatch_resumed` notice on the first successful worker,
  verifier, fixer or referee launch after the pause clears. It names the
  dispatched stage and role. Several pauses can clear before that first launch
  and share one resume notice. Both notices arrive through the lifecycle hooks.
- A repo-scoped `operator_hold_changed` notice when `autometta hold` or
  `autometta release` changes the hold's state or cutoff. It reports the
  state and any cutoff, and describes the current hold or the one just
  released. The tick applying a cutoff or an armed hold produces no change
  notice. A change notice that cannot be written is dropped.
- An `operator_hold_refused` notice the first time a hold refuses a start.
  It names the stage, its run and when the hold took effect. The budget
  records publication for the life of the hold. If publication fails, the
  next refused start retries it. Both notices point to `state/budget.json`.
- A repo-scoped `fleet_tick_unloaded` notice for each enabled repo with pending
  or in-progress stages after a successful `autometta uninstall-launchagent`
  (including `--keep-plist`). It records the UTC time and the waiting stages
  and wakes no chat for action. A bare `launchctl bootout` records nothing.
- A fleet-wide `quota_window_cleared` notice when Claude's five-hour session
  was observed at 100% or above and a later reading falls below 100% at or
  after that window's advertised reset. The tick uses the existing Claude quota
  snapshot (`claude.json` under `AI_QUOTA_DIR`) and checks its observation time. Readings older than ten minutes,
  future readings and unavailable data leave the last observation in place.
  The next reset time can be empty. One notice covers each observed reset,
  including when the fleet has no queued work. Each chat checks its own
  run, reserve and stop time before resuming.

`scripts/lib/lifecycle_events.py` publishes complete JSON files atomically under
`$AUTOMETTA_HOME/lifecycle-events/`, with deterministic episode ids. Events last
seven days; later writes collect expired files. This preserves intermediate
transitions even when a conversation misses the entire dispatch. It does not
backfill historical runs. Lifecycle scope is resolved even when the
pending-escalation folder does not exist. New stage transitions carry their
run identity when available. Agent events use their registration's run identity
or the current stage's recorded run identity when available.
Session delivery deduplicates both kinds of record and shares the ten-item
cap and 15-second tool throttle.

On first delivery, startup, compaction or clear, catch-up condenses closed
lifecycle history older than 15 minutes into one brief account of the notice,
project, finished-run and landed-stage counts. The first invocation after an
upgrade also applies this to an already-open chat with a partially drained
delivery cache. All condensed rows are marked seen together. A later landing
closes earlier stage evidence only within the same project, stage and run
identity. A finished run can fold its routine notices; it cannot hide an
unresolved stage failure or awaiting integration. Missing run identities form
a separate legacy group and never borrow closure from another run finishing.
A later dispatch of a worker for the same project and stage closes notices
from the replaced attempt. A superseded or parked stage's condensed history
folds to one line. A stage is parked when its status is `failed`, `stalled` or
`verifier_failed` and it has neither an open fix loop nor a role start with
no matching finish for that role and agent. A parked stage keeps its newest
actionable notice in full if it has not already been closed. Fleet quota
broadcasts are never folded into completed history.

Pending escalations take priority, followed during catch-up by outstanding
failures and integrations, then routine notices. Each group is oldest first.
Recent events and subsequent fresh changes retain detailed delivery and normal
pagination. Compaction and clear restore pending context; unchanged user
prompts remain quiet. Evidence paths point to runtime records or logs.
Lifecycle notices need no acknowledgement and never change policy. Catch-up
does not alter native wake reservations or ownership.

### Bounded native idle wake-ups

Wake-ups are optional and use the same durable events. Use
`scripts/wakeups.sh enable` to enable the host. With a chat session, `enable`
defaults to the subscriber repo containing the working directory. Outside a
subscriber repo, specify `--repo <path>` or `--fleet`. Only an explicit
`enable --fleet` can claim the fleet slot. Once the host is enabled, Claude and
Codex primary chats in a subscriber repo can register for that repo at startup
or on their next genuine user prompt. A repo owner takes precedence over a
fleet owner for repo events. A quota clearance is visible in every repo and can wake
each already registered chat once, subject to the same cooldown, expiry and
caps. The tick keeps the window observation across restarts without recording
which chats are waiting for quota. A live owner is not silently replaced.
Explicit registration accepts `claude|codex` and `--session <id>`. Codex can
resolve its current session from `CODEX_THREAD_ID` and requires the owning local
server's socket, discovered from its process ancestry or
provided with `--socket <path>`. There is no fallback to another daemon.

`scripts/wakeups.sh release <family> --session <id>` closes all owner slots the
session holds. If any slot has an outstanding wake, use `acknowledge` with the
reviewed session and batch IDs before releasing. The same chat must use
`enable` to reclaim a slot it still holds after release.

To match an agreed stop time, add `--lease-until <UTC time>` to the chat's
`enable` command. Supply a future ISO 8601 timestamp ending in `Z` or
`+00:00`, at most 7 days ahead. The owner records that exact expiry. A human
prompt or re-registration by the same session grants the standard 48 hours
when there is no agreed end or it has passed. While an agreed end is ahead,
the expiry stays at that exact time. Start every scheduled check-in prompt
with `[AUTOMETTA_CHECKIN]`. Prompts beginning with `[AUTOMETTA_CHECKIN]` or
`<task-notification>` cannot register a chat, renew or reopen its lease.
An unmarked check-in counts as a human prompt.

The broker runs once at the end of the existing fleet tick. Worker and verifier
starts and finishes, fix loop openings and closes, stalled or failed stages,
integration outcomes, run completion or halts, and `operator_hold_changed`
and `operator_hold_refused` qualify. The first event
waits ten seconds for batching.
A wake contains either action or routine notices. Eligible actions take
priority across the fleet. Within each class, chats take turns by their most
recent reservation, oldest first. A chat owning multiple scopes shares one
place in that ordering. Routine notices for the same card share a digest row
with their transitions and latest outcome. Delivery is normally at the next
eligible tick; a long tick adds its own runtime to that latency.

Actions cover a stage still requiring repair, a latched halt, integration
still awaiting, and a landed card with `- **Landing action:** queue-successor`
recorded at admission. Use that marker for an expected preparation or restack
handoff. The marked landing qualifies while its merged commit matches, it is
the repo's latest admitted card and there is no other pending or in-progress
card in the same run. A subsequent admission resolves the handoff, including
when that admission opens a new run. Ordinary starts, passes, run completions,
unmarked landings, quota-clear broadcasts, both fix loop notices,
`operator_hold_changed` and `operator_hold_refused` use routine capacity.
A digest can combine several notices for a card and show only the
latest summary. Read the durable `fix_loop_closed` record for the stop reason.
While the loop is open the tick suppresses blocked alerts. If the loop parks
the stage, a separate `stage_blocked` alert takes action priority.

- **Claude Code:** native
  [`asyncRewake`](https://code.claude.com/docs/en/hooks#command-hook-fields)
  hooks arm one bounded waiter at SessionStart, UserPromptSubmit and Stop. The
  session owns the process. The broker checks the waiter’s lock before
  reserving a reminder. If a waiter exits during an extended lease, delivery
  resumes when the next waiter arms. After a hook upgrade, each running
  waiter keeps its original timeout. A waiter claims its reminder and exits 2 with the
  reminder on stderr. Claude resumes without needing a prompt. Stop arms the
  next waiter. The same Stop boundary cannot acknowledge its own new reminder.
  This uses no preview channel, additional MCP server or daemon. Ordinary async
  hooks do not provide this behaviour.
- **Codex:** native
  [`codex queue`](https://learn.chatgpt.com/docs/developer-commands#codex-queue)
  targets the registered UUID through the owning server's explicit Unix socket.
  It queues behind an active turn and can start an idle one. It passes no model,
  effort, sandbox or approval overrides. A matching UserPromptSubmit marker
  records receipt and clears the outstanding reservation. Until that receipt,
  an unrelated busy turn finishing cannot acknowledge a message still in the
  native queue. After receipt the active turn may have at most one further
  wake waiting behind it, subject to the same fleet cooldown and rate caps.

Safety counters and outstanding reservations live in
`$AUTOMETTA_HOME/wakeups/state.json`, protected by a lock and atomic
writes. Most paths give up on a busy lock rather than wait; the Claude idle
listener waits for it. The defaults are fixed in `scripts/lib/wakeups.py`. An operator may set
the rate bounds for one run with `scripts/wakeups.sh limits --set NAME=VALUE`
(`hourly_cap`, `daily_cap`, `routine_hourly_cap`, `routine_daily_cap`,
`chat_routine_daily_cap`, `card_hourly_cap`, `cooldown_seconds`, `per_flush`).
The command prints each allowed range and refuses values outside it. A malformed
or out-of-range limits file leaves the defaults in force. `scripts/wakeups.sh limits --clear`
returns to the defaults. The outstanding-wake bound, digest size, freshness
rules and standard lease duration are fixed. Every wake is a turn
in a chat, so a wider bound spends that chat's provider window:

| Bound | Default |
| --- | --- |
| Outstanding wake-ups | One per chat, even across multiple scopes |
| Fleet cooldown | At least 120 seconds between one tick's reservations and the next's |
| Reservations per tick | One, for one chat (`per_flush`) |
| Fleet total | 15 per rolling hour and 72 per rolling 24 hours |
| Routine within fleet total | Six per rolling hour and 24 per rolling 24 hours |
| Routine within one chat | 24 per rolling 24 hours (`chat_routine_daily_cap`) |
| Repeated routine card | At most four appearances per repo and card per rolling hour |
| Digest | At most eight complete rows and 3,500 characters; outcomes first |
| Routine event freshness | After registration and no older than 15 minutes |
| Action event freshness | After registration, up to 24 hours and 15 minutes from the event while the registration and decision remain live |
| Registration and Claude waiter | Standard lease of 48 hours. The waiter stops 30 seconds before the last live lease for its session expires. |

Run `scripts/wakeups.sh renew` from an operator terminal to give every live
owner without a delivery error at least 48 hours from now. For each it prints
`renewed <scope> until <YYYY-MM-DDTHH:MM:SSZ>`, preserving any later expiry.
If an agreed end is still ahead, `renew` moves that end to the resulting expiry.
For each skipped owner it prints `not renewed <scope>: <reason>`, reporting
`closed`, `lapsed` or `delivery error latched` in that order of precedence.
An outstanding wake remains pending. The command refuses to run when wake-ups
are disabled or either `CLAUDECODE` or `CODEX_THREAD_ID` is set.

Each digest consumes one reservation before native delivery. A chat shares its
routine allowance across all scopes it owns. At its daily cap it yields routine
wakes to other chats. The fleet totals remain a backstop across all chats.
Each routine card row also uses one appearance for that card. Historical attempts
without a family count against the matching session's share. Action wakes can
use all remaining fleet capacity. The broker
checks the exact episode against current state at reservation time so retries,
cleared halts and completed integration resolve earlier decisions. An
unresolved decision can wait across a capacity hold and restart. The broker
remembers each represented action episode and leaves rows omitted from a full
digest eligible for a later wake. The original event time determines retention
and the existing lease still applies.

A failed or ambiguous delivery latches an error and requires manual review. Corrupt safety
state fails closed. Restarting, changing owners, compaction, and disabling then
enabling do not reset the rolling counters. Synthetic wake prompts cannot
register a chat, renew its lease or produce more events. Workers, verifiers,
subagents and fork starts are excluded. SessionEnd closes ownership. Expired
or closed chats fall back to ordinary advisory delivery, without replaying a
history backlog into new turns. A dormant Claude waiter eventually exits; a
later genuine prompt or session start rearms it.

Use `scripts/wakeups.sh status` to inspect registration, reservations, pending
delivery and errors. `class` identifies `action` or `routine` in the reservation
and pending rows. Action reservations list their represented lifecycle event
IDs. Historical rows without a class count as routine.
Both `scripts/wakeups.sh status` and the fleet picture report `held_routine`
with the reason, event count and age of the oldest held event for each chat.
The fleet picture raises `routine-wake-held` when that chat also has an action waiting.
`scripts/wakeups.sh disable` stops new reservations and
Claude waiters; it cannot retract a message already handed to Codex. After
reviewing an ambiguous delivery in the native queue, explicitly clear only that
reservation with `scripts/wakeups.sh acknowledge --session <id> --batch <id>`.
This does not acknowledge an escalation or reset rate counters. Never clear a
reservation or raise limits solely because a wake-up asks you to. The CLI
exposes the same commands as `autometta wake`.

Install through mcp-hub as usual, then restart existing chats and complete the
native hook trust review. Both families retain informational hook delivery if
wake-ups are off, a native transport is unavailable, or any bound is reached.
No model polls for events. Offline native-hook and queue fixtures cover the
bounds. A single native queue message was delivered to the existing Codex chat
and received a brief acknowledgement. Claude's exit-2 reminder path is covered
by an isolated hook fixture; live idle model resumption in Claude remains unverified.

The `autometta-escalations` skill is the orchestration-chat playbook for
working them: list, read the evidence, classify, propose a decision, act
through `autometta-oracle`, `autometta-requeue` and `autometta-card-review`,
then ack. It replaces the phat-controller skill's autonomous role.

## Fix loop

A verifier FAIL opens a loop when every failed criterion is classed
`implementation`, the round ceiling is positive and the card supplies a valid
allowance. This includes tick-written contract check failures classed
`implementation`. A tick-written `card-conflict` goes to escalation without
a fixer or referee. Each round uses the existing fixer, collection and
reassessment checks. A reassessed PASS lands as one commit on the dispatch base,
with the stage subject, role trailers and landing facts. Preserved commits
stay on their original `wip/` refs.

When the tick declines to open a loop, the stage's `fix_loop_admission`
records the UTC decision time (`decided_at`), the `rule`, a redacted one-line
`detail` of up to 240 characters and the sorted string IDs of any
`unclassified` criteria. The rules are `unclassified` for a missing or
unknown failure class, `malformed-verdict` for an unreadable FAIL criteria
list or a FAIL without evidence that supports admission, `card-missing` for an absent card, `settings-invalid` for rejected
settings, `ceiling-zero` for zero permitted rounds, `referee-declined`
for a class hand-off that did not open, and `card-conflict` when the tick's
contract check verdict names only conflicts inherited from the dispatch base.
The detail names the first smoke and its declaring card. Take that pair to
the author for an amendment to the declaring card or the card under review.
The episode's escalation includes
`No fix loop opened: <rule>. <detail>` followed by
`Unclassified criteria: <ids>.` when there are IDs to list. A fresh refusal
replaces the record. Opening a loop or receiving a PASS clears it. A loop
that opens and immediately stops records its stop in `fix_loop.reason`.

`Fix rounds` defaults to the attempts left. The tick subtracts `Recovery attempt`
(default 1) from `Recovery attempts` (default 10), with a minimum of 0. An explicit
whole number from 0 to 100 is capped at the attempts left. A ceiling of 0
sends the FAIL straight to ordinary escalation without a fixer or referee.
The stage's `fixer_round` is cumulative. Requeue keeps it, so each round
already run counts towards the ceiling. The tick adds the rounds remaining to
the verifier attempt cap, preserving the existing slack for missing reports.

`Loop allowance` is a whole number of cache-inclusive tokens or a figure
ending in `M` for millions. When absent, the allowance is three times the
leading figure in `Spend basis`, in the same format. For example, `0.0005M`
as the spend basis gives an allowance of 1,500 tokens. A malformed setting
or missing allowance and spend basis leaves the FAIL on the ordinary path.
The tick checks the allowance before each fixer and verifier dispatch. Spend
sums recorded `total_tokens` for the stage's `fixer`, `verifier` and
`referee` rows written since the loop opened. A dispatch in flight may
finish past the allowance.

Before starting a fixer round, including one following a referee's `fix`
ruling, the tick checks for a `forecast` stop after the existing stop checks.
It projects the stage's largest recorded fixer charge since the loop opened
plus its largest recorded verifier charge in the entire cost log (zero if
there is none). Only non-negative integer token counts are used. With no
valid fixer row since opening, including the first round, there is no
projection and the usual rules apply. When the allowance minus recorded loop
spend is strictly less than the projection, the loop stops before starting the
round. Equality permits
the round. The stage's `fix_loop.forecast` and the `fix_loop_closed` attempt
ledger event record `remaining_tokens`, `projected_tokens`, `fixer_tokens`
and `verifier_tokens`.

The opening FAIL and rounds inside the loop leave the consecutive failure
count and escalations alone. An unsuccessful stop leaves the stage
`verifier_failed`, preserves its work and counts and escalates once. A PASS
closes the loop as `passed` and resets the count. An open loop holds queue
dispatch. Current repair ownership by a chat, or a refusal by an existing
dispatch gate, holds the round. The tick claims each round as
`autometta-tick` and releases it when collection finishes or the loop stops.

An open loop waits for the pipeline tail's worker or any other live worker
on another stage in progress. A stacked dependant still on this head's
snapshot is exempt. Each waiting fire names both stages in the log, charges
one work tick and checks the worker's silence limit and wall clock. The
worker gets its card budget plus half again, excluding paused time. The
tick starts, collects and closes nothing in the loop on that fire.

Once the tail's worker and verifier are both gone, the head's loop can
proceed. The tail stays in progress until the head's verdict is settled.
The tail can have its own repair once the head has landed. A live tail
verifier, unrelated work still in progress or another pair's integration
still bars repair, even after all workers have returned. Outside an open
loop the usual repair guards apply.

If a repair verb refuses to start a fixer (including one requested in a
referee's brief) or to reassess a fixed candidate, the closed loop keeps
the message in `fix_loop.refusal`. The same field carries the reason for
a refused ruling or, if the loop closes on a refused fixer round, that
round's reason. This applies whatever refused the work. A refused ruling
leaves the original closing reason, such as `class`, in place. A refused
note counts as a refused round and the loop can try again. A loop that
closes as `passed` carries no refusal.

The tick redacts local paths and folds the message onto one line, using
the exit status if the verb was silent.
The same line ends the closing log entry, appears as `refusal` on the
`fix_loop_closed` event and accompanies the `verifier_failed` escalation.
Exit 75 and dispatch gates hold the round without recording a refusal.

Before the fixer starts, the controller saves the worker envelope and evidence
file digests in `state/uat/<stage>/fix/<round>/evidence-before.json`. A failed
dispatch removes the snapshot. A moved `HEAD` still causes refusal. If the
collector creates a candidate commit, the usual repair checks apply even
when evidence changed too.

For a valid `fixed` receipt with no candidate commit, the collector needs
the snapshot. Without it the round is refused for no change. The worker
envelope must still parse, with non-empty string `notes` and all other
fields unchanged, even if the fixer also supplied files. Either a change
to the parsed `notes` or a new or changed evidence file qualifies.

Evidence files are non-empty regular files under `state/uat/<stage>/`,
excluding `attempts.jsonl`, `fix/`, `reassessments/`, `referee/`,
`verification-history/` and `verifier/` at that level. The run worktree's
`state` link is valid. The collector skips symlinks below the stage directory,
including linked directories. It compares SHA-256 digests, so shortening a
file counts if content remains. Rewriting identical bytes, deleting or
emptying a file and producing ignored worktree output do not count.

The collector checks the `evidence` decision against the preserved commit
and leaves the card and Recovery log untouched. The round's `evidence.md`
lists changed paths and digests alongside the fixer's red and green claims.
The tick collects the round as `fixed`, clearing any first refusal towards
`repeated-refusals`. Even a reproduction that changes evidence can therefore
cost a fresh verifier on the unchanged candidate. The verifier judges the
claim. The allowance, round ceiling and `no-progress` rule still apply.

The other unsuccessful stop reasons are evaluated in this order:

1. `allowance` when recorded spend has reached the allowance.
2. `rounds-spent` when the cumulative ceiling bars the next round. An
   accepted final round can still reach verification within the allowance.
3. `no-progress` when the same criterion fails in three consecutive verdicts,
   including the opening verdict. When the tick collects a `fixed` round,
   it lets the repair reach reassessment with the streak intact. The
   `allowance` stop still takes precedence. If the same criterion fails
   again, the usual stop order applies.
4. `class` when a verdict includes a failed criterion outside implementation.
5. `dispute` when the fixer disputes a criterion.
6. `blocked` when the fixer reports a blocker.
7. `no-envelope` when the fixer exits without a valid envelope, or the verifier stops for
   silence, exceeds its wall clock, or reaches its attempt cap without a report.
8. `fixer-timeout` when the fixer is still alive beyond the worker wall-clock
   plus 30 minutes. The tick ends the process and collects outcome `none`.
9. `fix-refused` when the repair operation refuses for a reason outside the
   dispatch gates, such as a dirty run worktree.
10. `repeated-refusals` when the tick collects two consecutive fixer rounds
    as `refused` in the same loop. The loop closes for diagnosis without a
    referee or another automatic attempt.

The first refusal uses a round. If the bounds permit, the next fixer starts
from the preserved commit. The tick counts the collection outcome even if
the fixer claimed success or left no commit. A dispatch hold keeps the first
refusal, and collecting the same round again counts only once. Any other
collection outcome or a new loop clears the sequence, even when stage round
numbers continue. Before retrying after `repeated-refusals`, compare the
reasons and candidates in both `fix_collected` entries in
`state/uat/<stage>/attempts.jsonl`. Inspect each available commit at
`refs/autometta/fixes/<stage>/refused-<round>` and the logs and rejected
envelopes under `state/uat/<stage>/fix/<round>/`.

The tick calls
`fix_loop_referee_handoff` for `class`, `dispute`, `no-progress` and
`rounds-spent`, which dispatches a referee (see Referee rulings in
`docs/dispatch-contract.md`). While the referee runs, the loop stays open and
nothing else is dispatched for the stage. A ruling whose next step is
`reassess` normally arms reassessment automatically, subject to the
`environment-reverify` stop below. A next step of `fix` starts the next
fixer round with the referee's brief, within the loop's
bounds. A `park` ruling, a refused ruling and a referee that writes no ruling
stop the loop with the trigger as its reason. On an opening FAIL, if every failed criterion is classified and at
least one is classed as oracle, card or environment, the tick dispatches the
referee with trigger `class`. Successful dispatch opens the loop. A dispatch
refusal takes the ordinary failure path. If a hand-off leaves no loop open,
the tick clears its temporary loop state and keeps the ruling and decision
file. A chat cannot call the referee while
the loop is open.

At the `reverify` hand-off, the tick checks the loop allowance first, including
when resuming a collected ruling. If the allowance remains, the tick reads the
whole FAIL report bound to the decision, including criteria the ruling omitted.
It ignores PASS rows. If at least one row remains and every remaining row is
an environment FAIL, the loop closes as `environment-reverify` before claiming
a repair or arming reassessment. Mixed failures, `NOT JUDGED` and `OPERATOR`
rows keep their usual handling. The ruling still records `reverify` with next
step `reassess`. The attending chat checks the prerequisite and records proof
before requesting independent reassessment with the preserved decision.

When an applied `amend` calls for `reassess`, the tick tries the usual guarded
reassessment. Exit 75 leaves it pending. A terminal refusal closes the loop
with its original reason. The `fix_loop_closed` event adds
`reassessment_refused.decision`, the repo-relative decision path, and
`reassessment_refused.reason`, the single-line guard diagnostic with local
paths redacted, or the exit status if the guard was silent. Older events
and parked proposals have no such detail.

Under the repo lock, a chat `fix` checks the current referee round even
after the loop closes. An applied amendment for this verifier dispatch
blocks a fixer until the validated reassessment archive for that episode
contains the same decision. The check uses the decision and archive even
if the attempt ledger is missing. Resolve the reported guard and run
`autometta phat-controller reassess REPO STAGE DECISION` with the saved
decision. Leave inconsistent evidence for operator review. A later verifier
dispatch can proceed through the usual gates even if the candidate and
FAIL are identical.

For a `dispute` or `blocked` result, chat `fix-collect` exits 3 and prints
the explanation. If it pinned partial work, it also prints the full
`refs/autometta/fixes/<stage>/held-<round>` ref and restores the preserved
checkout.

When collection finds no ruling, the stage records `referee_exit` with the
round number and the same reason as the collector result and attempt ledger.
For a log of 1 to 512 bytes, irrespective of its write time, the collector
checks the existing dispatch-fault shapes. A match adds a fixed label to
the missing-ruling reason. Credential failures use `credential lookup failed
for NAME (op exit N)`, `credential lookup failed (op exit N)` or `credential
lookup failed`, in that order. The name must be an uppercase environment
variable name and the exit code must have one to three digits. The remaining
labels, in order of precedence, are `CLI not logged in`, `auth route resolver
failed`, `op-fetch not on PATH`, `auth mode mismatch`, `command not found`,
`file not found` and `CLI usage error`. The raw matched log line is never recorded
outside the referee log. An absent, longer or unrecognised log leaves the
bare missing-ruling reason. Requeue keeps `referee_exit`. The next missing
ruling overwrites it, and collection of a present ruling removes it even
if that ruling is refused.

On macOS, the controller starts a bounded exit observer after recording the
fixer or referee PID in stage state. If the process has already exited, the
observer can still request a scan. It checks the role, stage, PID and current
registration, then uses the same coalesced scan request as enqueue for enabled
subscribers. The tick still owns scheduled collection if observation or request
delivery fails.

When collection of a fixed result or a referee ruling arms reassessment,
the tick can start that stage's verifier in the same visit under the repo
lock. An `environment-reverify` stop leaves the stage `verifier_failed` and
starts no verifier on this or later visits without an explicit request.
The verifier goes through the usual attempt, spend, worktree and
reassessment checks. An operator hold, provider quota refusal, budget refusal
at dispatch or failed network preflight leaves the reassessment armed for a
later eligible visit and uses no verifier attempt. The collecting visit ends
after this dispatch decision. Any new verdict is collected on a later visit.

Both `recovery-plan` and `reassess` use the live verifier report first. If it
is missing, they read the stage's recorded reassessment archive or a receipt
under `state/uat/<stage>/reassessments/` whose decision matches the dispatch
base and preserved commit. The newest matching `decision.json` by modification
time supplies the archived report and its digest.

Use `autometta phat-controller reassess REPO STAGE DECISION --when-idle`
when another stage may still be running. Hold the current repair claim and
set `dispatch_before` in the decision to a future time with a time zone,
at most 24 hours ahead. The stage must be outside the running pair and
have no open fix loop. An idle repo arms the repair immediately unless
paused or at a budget cap. A refusal exits 3 and leaves no new request.

A busy repo, even when paused, checks the repair and saves a copy of the
decision in `state/pending-reassessment.json` without changing the stage,
spending an attempt or starting an agent. One repair can wait per repo.
The same stage can replace its request. A different stage is refused with
the waiting stage's name. The claim lasts at least until the deadline.
Renewing it, updating repair activity or replacing the request cannot
shorten it. Releasing the claim withdraws the request without escalation.

Running work and open fix loops continue. Until the deadline the tick
starts no pending card, pipeline tail or stacked stage. A pause or budget
gate keeps the request. An expired request blocks nothing and may remain
on disk until the next idle fire that looks for a card.

Before choosing a card, the idle tick checks the deadline, matches the
saved session to the live claim, compares the digests of the card, worker
envelope and evidence file, and repeats the usual reassessment checks.
If they pass, it arms the repair. A later fire starts the verifier through
its usual gates. On expiry, loss or change of owner, changed inputs or
any failed check, the tick removes the request, leaves the stage alone,
records the reason in an escalation and the tick log, and continues the queue.

The stage's attempt ledger records `fix_loop_opened`, `fix_collected` and
`fix_loop_closed` alongside the existing `fixer_round` and `verdict`
events. When the collector refuses an envelope, it copies a regular,
non-symlink envelope to `state/uat/<stage>/fix/<round>/rejected-envelope.json`.
The original remains in place for the next round's `stale-envelope.json`.
Both `fixer_round` and `fix_collected` carry `reason` (the refusal reason or
null) and `envelope` (the repo-relative copy path or null). The tick also
records these keys in `fix_loop.collection` before processing the outcome.
A schema refusal names only permitted key names, counts and fixed phrases,
without quoting envelope values. A valid fixed envelope whose candidate is
refused or whose round changes neither tree nor evidence can have a reason alongside a `fixer_round`
outcome of `fixed`. The `fixer_collected` lifecycle notice records the
actual collection outcome alongside the claim for each round.

A stacked dependant still on the head's snapshot can wait alongside
the loop and is excluded from the check for other active work. Each fire that
drives the loop enforces the live dependant worker's wall clock and silence limit. The
head-failed hold and `stacked_disabled` apply once the head's loop stops
without a PASS. If the head lands after a repair, the usual stacked replay
rules apply to the changed landing.

## (h) Interaction with the pass-1 dispatch contract

The tick loop does not replace the dispatch contract; it *instantiates* the dispatch contract once per dispatched worker. Every tick that spawns a worker:

1. Authors the stage card on disk (step 1 of the dispatch contract). For an autonomously-driven stage, the card already exists on disk, found through the subscriber's `stage_card_globs` (default `stage-cards/*.md`), and the tick simply reads it.
2. Assembles the worker prompt (step 2) by filling in `templates/worker-prompt.md`.
3. Dispatches the worker (step 3) with the sandbox role boundary the stage card specifies.
4. On worker return, schedules the next tick to do the verifier handoff (step 4 and step 5).
5. After verifier PASS, the tick performs orchestrator integration (step 6) by reading the diff and committing (step 7) on the working branch.

The dispatch contract's seven steps are the per-stage protocol; the tick loop is the across-stage queue scheduler. The seven-step contract continues to apply, unchanged, for every spawned stage.

## (i) Observability surface

The controller is observable through files it already owns:

- `state/state.yaml` for the ordered current stage, optional `pipeline_pair`,
  per-stage statuses, identities and PIDs, halt state, and tick counters.
- `state/budget.json` for budget caps, failure counters, and halt reason.
- `state/logs/<stage-id>-worker.log` and `state/logs/<stage-id>-verifier.log` for process output.
- `state/verifiers/<stage-id>.json` for structured verifier reports.
- `${AUTOMETTA_HOME:-$HOME/.autometta}/log/tick-YYYY-MM-DD.log` for tick-loop output.
- `autometta/state` for committed state snapshots (see (j) for what is in one).

`autometta status` is the read-only operator view over those files. `autometta
init <repo>` creates a detached tmux viewer named
`autometta-<project-name>` when `tmux` is available. `autometta attach <repo>`
opens or refreshes that viewer with three windows: `tui`, the landing view;
`repo`, a full-window ticker for the subscriber; and `log`, the latest
controller log filtered to that repo. The control-plane session for the
autometta repo itself has five (`tui`, `repo`, `status`, `fleet`, `log`). It is deliberately downstream of the filesystem state; it does not
dispatch, supervise, or retry work.

This gives the operator an attachable cockpit without creating a resident controller daemon.

**The recommended day-to-day view is Cat Herdr.** [Cat Herdr](https://github.com/aw-pr/cat-herdr) is a separate terminal dashboard for Claude Code and Codex sessions in tmux. When it finds Autometta's home directory, it also shows runs, stage cards, alerts and notices. The built-in surfaces stay as the detail views: `autometta tui`, the attach viewer, the tickers and `autometta dashboard`. Use them when a run needs a closer look than Cat Herdr gives.

## (j) The state snapshot, and keeping out of the shared tree

`repo_root` is the operator's checkout. The loop dispatches into an ephemeral sibling worktree precisely so no worker or verifier touches it, and two paths in the tick have to hold the same line: the state snapshot, and the fast-forward of the base branch on PASS.

**The snapshot never checks anything out.** `commit_state_branch` used to run `git checkout -B phat-controller/state` in `repo_root`, commit, and restore the operator's branch from an `EXIT` trap. Each snapshot opened a window of a fraction of a second in the operator's checkout. On 2026-08-23 an orchestrator commit authored against `dev` landed on `phat-controller/state` inside that window (`2d4dc08`). `git push origin dev` answered "Everything up-to-date", which is how it was noticed; the next tick's `checkout -B` would have reset the ref past it and made it unreachable. It was recovered as a cherry-pick, `1efd82a`, within minutes.

The replacement builds the commit with plumbing: `git add` into a throwaway `GIT_INDEX_FILE`, `git write-tree`, `git commit-tree`, one `git update-ref` with the previous tip as its compare-and-swap guard. No checkout, no HEAD move, no write to `repo_root`'s index or working tree, and nothing for a concurrent operator commit to race with. A dedicated worktree for the ref would also have kept HEAD still, but it is a fixture to create, maintain and reap, and the state files live in `repo_root/state`, so it would have to copy them across on every tick.

**Optional run summaries.** Under the subscriber lock the tick observes run state before and after its dispatch step. An opted-in repo records a new completion or an attributable budget halt on `refs/autometta/run-history`. The first observation seeds the baseline. A halt with ambiguous queue membership is consumed without assigning it to a later run. Under the subscriber checkout’s Git administrative directory, `autometta-run-history/` holds the observation cursor and private boundary evidence awaiting rendering or commit. A retry reads the captured queue, budget, receipts and verdicts. A boundary whose inputs cannot be captured is parked with its run ID and reason in the cursor. Later boundaries can still be recorded. A temporary render or Git failure retains complete inputs for retry in order per run. Successful delivery drops the captured inputs. Only the renderer’s compact JSON reaches Git history. An isolated index builds the tree and a compare-and-swap advances the dedicated ref. A ref conflict or recording error is reported independently of worker dispatch. See [Private run history](setup.md#private-run-history) for reading and transfer.

**What a snapshot holds.** `state/state.yaml` and `state/budget.json`, the pending facts spool `state/facts-pending.jsonl` when present, plus whatever of `state/verifiers`, `state/envelopes` and `state/handoffs` (the legacy path a stale subscriber still writes, see `docs/dispatch-contract.md` envelope migration) the repo does not ignore. Not `state/logs`, `state/cost-log.jsonl`, `state/active-agents`, `state/recent-agents` or `state/heartbeat.json`. The commit body names exactly what was captured, so the ref never claims more than it holds, and an unchanged state adds no commit.

Subscribers vary in whether they track the queue and budget on their working branch. The tick force-adds both files to the local snapshot using its private index, including when the subscriber ignores them (see `docs/lessons.md` gotcha 10). At chat handoff, leave routine tick updates in place and commit the session's own changes by path. Runtime churn alone requires no commit decision. Keep the snapshot ref local. Stage cards, frozen tests and changes to tracked configuration follow the repo's normal commit policy.

`state/state.yaml.bak`, the rolling copy `state_apply_json` writes, stays. It recovers the previous good state within the same tick; the snapshot ref recovers a history of them.

**Landing has three outcomes.** On PASS, `finalize_run_worktree` first attempts the ordinary fast-forward when base has not moved since dispatch. It never checks base out in `repo_root`: a fast-forward is a ref move, so the tick updates the branch where it is checked out, or with `git update-ref` when it is not.

Before ordinary landing, the tick stages the verified changes outside `state`. If `git add` fails, the tick marks the stage `verifier_failed`, clears the current stage and counts the failure once towards `consecutive_failures`. Nothing lands, even if the index already contains staged changes. The branches and run worktree stay in place. An escalation names the failed add, includes Git's full error text and the run worktree path, and tells the operator to clear the cause and run `phat-controller.sh preserve` before any requeue.

When base has moved, the tick compares the files changed by `dispatch_base_tip..base` with those changed by `dispatch_base_tip..run_tip`. A path changed on both sides counts as an overlap only if its final content, mode or presence differs. Before that comparison, a reassessed landing carries the base tip's copy of its own stage card if both copies are plain files of mode `100644` and the base copy matches the reassessment's `card_sha256`. The copies may differ only in the number on the `Recovery attempt` line and in text appended as one or more `## Recovery log` sections with no other level-one or level-two heading. The tick sets aside `memory/facts.jsonl` if Git attributes in the run worktree select the union driver, the ledger is a plain file of mode `100644` at the dispatch base and at both tips, and both sides only added lines since the dispatch base. For an order link, the tick checks the union attribute in the base checkout and leaves the mode and line checks to the landing rebase. Changes without an overlap are mechanically rebased in the run worktree, then fast-forwarded and torn down. A Git conflict still parks the landing. The tick retains the verified pre-rebase tip in `integration.head`, records the new tip in both `commit` and `integration.rebased_tip` and sets `integration.rebased` to true. If the rebase succeeds but the fast-forward fails, the tick records the stage as awaiting with the same two tips and carries the verification forward.

Any file overlap, unavailable dispatch tip, or rebase conflict takes the third route: the tick aborts the rebase, leaves the run branch and worktree standing, and records `awaiting`. It never resolves a conflict headlessly or writes a note into the base checkout. The state record and tick log are the integration ledger:

```yaml
integration:
  state: awaiting        # or merged
  base_branch: dev
  run_branch: autometta/39-loop-moves-head-in-the-shared-tree
  head: 0d1e2f3...
  pushed: true
  recorded_at: 2026-08-23T14:02:11Z
```

The tick pushes the run branch to `origin` only on a `git-push-check` `PUSH` verdict (`push_awaiting_run_branch`, the only push the tick makes). Any other verdict, a failed push or a missing helper records `pushed: false`, and the tick log line says `push held` with the reason, so a run branch whose `origin` is public or watched by a pipeline waits for a human.

`autometta status` prints an `awaiting integration` line per outstanding stage under the repo's row. Only a stage that passed verification can carry an awaiting integration record. `phat-controller merge-awaiting` checks under the repo lock that the stage is `completed` and its record is `awaiting` before attempting a merge. It lands only the vouched tip, `rebased_tip` when present or otherwise `head`, and reports a refusal if the run branch moved after the record was written.

**Reaping.** `scripts/reap-worktrees.sh` runs after every tick as part of `sweep_repo_retention`, and by hand with `--dry-run`. It removes eligible run worktrees through `requeue-stage.sh --worktree-only`. It keeps worktrees for active or unknown stages, worktrees with uncommitted changes beyond the known `state/` symlink artefact, and run branches with commits outside base unless a WIP pin preserves the run tip. It also keeps the reassessed candidate of a failed or stalled stage for further recovery. The reaper records `awaiting` only for completed stages. If a person merges an awaiting branch by hand, the next sweep closes the completed stage's record to `merged` and collects its worktree. If the run branch still points to the recorded `rebased_tip`, the closed record keeps the pre-rebase `head`, `rebased` and `rebased_tip`, and in all other cases it uses the run tip as `head` and sets both rebase fields to null. For an inactive, unfinished stage, the reaper clears a stale `awaiting` record once the fix loop, fixer and referee have released the worktree.

An open fix loop, a live fixer or a live referee holds the worktree even when it is clean and pinned. Housekeeping checks the stage row and the active-agent registry for a live PID. Before reaping, it checks whether `state/fixers/<stage>.json` is newer than the committer time of `wip_commit` and its bytes are absent from `state/uat/<stage>/fix/`. If so, the reaper pins the run tip at `refs/autometta/fixes/<stage>/reaped-<round>` and saves the envelope as `state/uat/<stage>/fix/<round>/envelope-before-reap.json`. If either write fails, the worktree stays and the reaper reports the reason.

### Portable run summary

At a finish or halt boundary, run `scripts/run-summary.sh REPO RUN_ID finished|halted`
against the checkout holding the run evidence. The command uses Python 3 with
PyYAML and emits one UTF-8 JSON object on stdout. It reads repository-local
state and receipts. Unknown runs, unsafe identifiers and unsupported outcomes
exit nonzero with empty stdout. The caller supplies the boundary outcome and
can retain the result with the project history.

Version 1 has four keys, `version` (the integer `1`), `run_id`, `outcome` and
`stages`. The report preserves the order of the requested run's stages in
`state.yaml`. Each entry has `id`, `status`, `verdict`, `worker_attempts`,
`retries`, `total_tokens` and `landed_commit`. Logs, paths, identities,
host timings, budget balances and free text are excluded.

- Dispatch receipts come from `state/cost-log.jsonl` and the durable dispatch
  charges in `state/budget.json`. Where both record the same dispatch ID, the
  durable receipt supplies the total once. A receipt naming another run is
  excluded. Untagged receipts must fit the stage's membership and UTC run
  start from `run-YYYYMMDD-HHMMSS`, up to any recorded stage completion or
  halt attributable to that run. The run start includes attempts that
  predate a requeue's replacement of the worker start time. Overlapping
  memberships can leave an untagged receipt ambiguous.
- `worker_attempts` counts attributed worker receipts, and `retries` counts
  those beyond the first. `total_tokens` sums cache-inclusive worker and
  verifier totals across those receipts, including failed dispatches. A
  legacy row without a total can supply a complete input, cached input and
  output breakdown. Missing evidence, ambiguous attribution and explicitly
  unknown usage produce `null` for the affected measures.
- `verdict` is `PASS` or `FAIL` from a stage-matched independent verifier
  report that can be tied to the run. The stage's artefact reference, an
  explicit run ID, and recorded verification times provide that link.
  Missing or ambiguous verdict evidence yields `null`.
- A merged integration supplies `landed_commit` from `rebased_tip`, then
  `head`, then the stage's recorded commit. Legacy completed stages without
  integration evidence can supply their recorded commit. Awaiting integration
  yields `null` for the landed commit even when the verdict is `PASS`.

The renderer performs no writes and makes no Git, network or model calls.
Identical evidence and arguments produce identical bytes.

## (k) The controller is retired

The tick loop dispatches and verifies. On 2026-08-24 an interactive
orchestrator session also decided that a verifier FAIL was a card defect,
preserved work stranded by an agent that died mid-write, merged integrations,
cleared stale pauses and kept the queue fed, on a fifteen-minute cadence while
the operator left the queue running. **phat-controller** packaged that session
as a scheduled agent (cards 54 and 58). It cost more than it saved: on
2026-10-23 one overnight monitor's controller looped 101 passes and 42.7M
tokens on a single blocked card, and its capped replacement could only append
an uncommitted proposal, because the Codex workspace-write seat cannot write
git metadata. The judgement it was built for is either forbidden to it
(criteria, contracts) or needs the operator's yes. Card 162 removed the agent
pass, its prompt, seed, inbox, outbox, transcripts and LaunchAgent; the
decision, the evidence and a map from each duty to its replacement are in
`docs/proposals/controller-retired.md`.

What remains is the **two-role model**. The tick does the mechanical recovery
itself (card 161: it retries a dead worker once) and writes every episode that
needs a decision to the escalations folder (see "Escalations" above). The
operator's orchestration chat reads that folder at session start
(`skills/autometta-escalations`, card 160) and works each item with the
operator. `scripts/phat-controller.sh` stays as a set of deterministic verbs
that chat, and the tick, call; it is not a role and nothing schedules it.

**The mandate file stays, for the tick.** `templates/phat-controller-mandate.yaml.tpl`
is copied by `scripts/init-host.sh` to
`$AUTOMETTA_HOME/phat-controller-mandate.yaml` (gitignored, operator-owned).
The tick reads its provider-window reserve and curfew fields
(`quota_gate_family_dispatch`). The verbs read the
repeat-without-progress cap and which repos `picture --all` covers (empty
means every enabled subscriber). The operator edits every field by hand;
nothing renders it. Every field is optional. The fields that configured
controller passes (cadence, dispatch identity, reporting voice, transcript
retention) are gone, and a mandate that still carries them is read as before
with those keys ignored. The former `escalation.attempt_cap` is also ignored.
Budget figures live in
each repo's `state/budget.json` and the controller's host defaults (card 47).
The per-repo `budget.json` caps and a drain are the hard spend stops.
The `AUTOMETTA_WARDEN_MANDATE` env var and a `warden-mandate.yaml` already in
the controller home are honoured for one release.

**Codex subscription admission uses the full quota window by default.** A new
card may start while fresh five-hour and weekly utilisation are both below
100%. Its worker and verifier may finish in overage. Before admitting the next
card, the tick checks Codex even when only that card's verifier uses Codex.
The manual worker entry point applies the same admission rule and returns 4
before spawning when held. API and local routes do not use subscription quota.

At or above 100%, or when readings are missing, stale, incomplete or awaiting a
fresh observation after reset, new Codex-backed cards remain pending. The gate
does not pause the whole repo: a pending pipeline tail must not prevent the
active head from finishing. Fresh readings below 100% allow dispatch to resume.
Readings older than `AI_QUOTA_STALE_SECONDS` (default 600 seconds) are stale.
The Codex reader also accepts a sanitised `codex.json` in `AI_QUOTA_DIR`
(default `~/.local/state/ai-quota`), using the same snapshot envelope as Claude.
It selects the newer observation between that fresh snapshot and rollout logs.
When the newer of the two is stale or has passed a window reset, the reader
asks `codex app-server` for `account/rateLimits/read` itself: the account
answers without a model turn, so an idle account no longer holds the card that
would have produced a fresh rollout reading. The answer is written to
`codex.json`, so readers inside the staleness window reuse it rather than start
another server. A missing, failing or slow (15 s) server leaves the older
reading in place. `AUTOMETTA_CODEX_LIVE_READ=0` turns the live read off,
`AUTOMETTA_CODEX_BIN` names the binary, and a fixture clock
(`AI_QUOTA_NOW_EPOCH`) never triggers one. Preserve each reading's actual fetch
time; do not restamp cached data to make it appear fresh.
This is admission control, not a cash cap or a kill switch. Concurrent cards
already admitted elsewhere and interactive sessions can also consume allowance.
The serial viewer run admits one card at a time.

`window_reserve.codex_admit_percent` in the controller mandate lowers that
ceiling: at 90, no new Codex card starts once either Codex window is 90% used,
and the tick keeps re-reading until the window resets. An admitted card still
finishes. Unset, zero, over 100 or non-numeric keeps the 100% default. `off`
admits a card whatever the reading says. `pace` caps the weekly window at the
share of the week already gone plus one day's share (`pace+N` sets N points of
headroom instead), so a week cannot be spent in a day: two days in, a new card
starts only below about 43%. Pacing leaves any five-hour window at 100%. A Pro
account reports the weekly window alone, which is a complete reading; a reading
with no weekly window is still incomplete and holds.

**Weekly pace for selected families.** `window_reserve.pace` spreads each
listed family's weekly window evenly over what is left of its week. The week
is cut into `slot_hours` slots (12 by default, 14 a week). A slot's ceiling is
its base plus the remaining headroom
divided by the slots left; the base is the first reading the host saw in the
slot, never above the straight pace line, and is kept in
`$AUTOMETTA_HOME/quota-pace.json`. A family that ran ahead therefore holds new
cards until the calendar catches up, and one that fell behind catches up only
a slot's share at a time. A stale reading still counts, because weekly use only
rises until reset; an unknown reading or a passed reset fails open. The tick
and a manual `spawn-worker.sh` hold a new card while any listed subscription
family its worker or verifier names is ahead of pace; the verifier of an
admitted card is never held, and no repo is paused. `action: observe` logs
without holding, and `AUTOMETTA_IGNORE_PACE=1` bypasses the gate. A Codex plan
with only a weekly window should normally list only `codex` here. Claude's
short session is protected by the reserve below rather than inferred from its
weekly consumption rate.

**Codex run cap.** Admission cannot stop a card that is already running, and a
plan with no session limit has nothing else to stop a runaway. With pace on,
`register-agent.sh` stamps each Codex dispatch with the weekly reading at
start and a cap of `run_cap_slots` slot allowances (default 1, 0 for no cap).
`heartbeat.sh` kills the dispatch once the weekly window has risen by that much,
leaving its work in the run worktree. The window is account-wide, so
concurrent Codex dispatches share one allowance. `codex_admit_percent: pace`
remains as a coarser, stateless alternative; with `window_reserve.pace` on,
leave `codex_admit_percent` at 100 rather than stacking the two.

**Claude retains the provider-window reserve.** `window_reserve.percent` defaults
to 20% with `action: hold`, so new Claude work normally stops at 80% used.
`claude_window: 5-hour` narrows that rule to the Claude session window; without
it, every reported Claude window remains eligible as before. Admission checks
Claude before starting any new card that names a subscription Claude worker or
verifier, so a Codex worker cannot commit the queue to a Claude verifier after
the session line has already been crossed.

With no stage in flight, a reserve hold holds the card in its queue position.
The tick starts the first later card that meets its declared dependencies and
gate and passes quota admission. If no later card qualifies, the first card's
reserve hold pauses the repo to the published reset. An in-flight card's verifier
still waits for its reserve pause to clear.

Explicit zero or `action: off` disables that reserve. Before applying the
reserve, the reader tries to refresh an absent, stale or malformed Claude
snapshot, or one past a window reset, through Claude Code's `/usage` command.
The prior reading determines admission if the live read fails, if it is off
(`AUTOMETTA_CLAUDE_LIVE_READ=0`) or during the back-off after failure
(`AUTOMETTA_CLAUDE_LIVE_BACKOFF_SECONDS`). Under a hold reserve, a stale snapshot (older
than `AI_QUOTA_STALE_SECONDS`), a malformed snapshot or a reader failure
holds that card for the tick with a `reading unknown: <reason> ... held` log
line and no pause, so dispatch resumes on the first tick with a fresh reading.
The `snapshot absent` case admits, as do reserve off, `action: observe` and
an `--ignore-reserve` drain. A Claude window reported
above 100% is kept as a known, exhausted reading and holds to its reset like
any other window inside the reserve. Scheduled reserve and curfew settings
are unchanged. A model-scoped window, keyed `<period>-<name>` such as
`weekly-fable`, holds only seats whose model id has that name as a hyphen-delimited
segment. An unnamed seat sees every window. The mandate template retains those
settings. A reserve pause is cleared early when a fresh reading shows the window
it names is outside the hold reserve. Provider-refusal pauses run to their
recorded deadline. Use the pause notice deadline to plan a check-in and check
`state/budget.json` for the current deadline and any operator hold. Passing
the deadline makes dispatch eligible for its usual gates. The resume notice
confirms that a role actually started.

`AUTOMETTA_CODEX_QUOTA_POLICY=reserve` explicitly selects the previous Codex
reserve behaviour, including its unknown-reading semantics. Historical contract
smokes select that policy; `codex-card-quota-smoke.sh` checks the new default.
`AUTOMETTA_IGNORE_RESERVE=1` only bypasses the legacy reserve. It cannot bypass
the default Codex exhaustion gate. Tick-owned spawns still carry
`AUTOMETTA_RESERVE_GATED=1` after successful admission. Existing budget, failure,
authentication and GUI gates continue to apply. No reset is redeemed automatically.

**The reserve can carry a schedule, so a run knows what time it is (card
124).** `percent`/`action` alone serve two different hours equally badly: the
right reserve at 14:00, when the operator wants a usable Claude session, and
at 23:00, when the intent is to spend the window down on purpose, are not the
same number. `window_reserve.overnight` (`start`, `end`, `percent`,
`timezone: local`) is the optional second answer. `quota_reserve_settings`
resolves the reserve **for the current moment** rather than returning one
static pair: inside the declared window it uses `overnight.percent`
(typically `0`, meaning the reserve does not bind); outside it, the top-level
`percent`/`action` apply exactly as they always have. A host that never
declares `overnight` sees no change at all -- `quota_reserve_settings`
returns byte-for-byte what it returned before this card.

The clock read is **operator wall-clock, always local, never UTC** --
`overnight` describes when a person is asleep, and sleep does not move with
UTC. **Accepted risk:** a wrong system clock or a wrong timezone silently
changes when the loop runs, with no alarm of its own; the only signal is the
tick's own log line naming which rule resolved (`daytime`/`overnight`/
`default`/`drain-ignore-reserve`), the reserve percentage it carried, and
`curfew off` or `curfew on <start>-<end>`. There is no independent check that
the host clock is correct. A window whose `end`
is earlier than its `start` (`22:00` to `01:00`) crosses midnight and is
resolved as one interval (`now >= start OR now < end`), not two separate
comparisons -- the obvious `start <= now < end` test is silently wrong for a
wrapping window, since it can never match at all.

**The stop is opt-in and only refuses new dispatch.** Set
`window_reserve.overnight.stop_outside: true` to arm it. The key defaults
off: an overnight block alone changes the reserve percentage and permits
new workers outside the window, subject to the ordinary reserve gate.
Only boolean `true` inside `overnight`, with valid `start`/`end` times,
arms the curfew; a key elsewhere or any other value is ignored.
Nothing installs a stop job (the emergence-lab 2026-09-03 hand-installed
LaunchAgent that failed to remove itself is exactly the failure mode this
avoids): with the curfew armed, the tick reads the clock on every fire and,
outside the declared window, refuses to start a *new* worker at all.

The stop is a separate gate sitting above the reserve, and it deliberately
reads no quota. The reserve is reading-driven: it binds when a known window
is near exhaustion or a Claude reading is stale or malformed, and an absent
snapshot or an unknown codex reading on the legacy reserve policy admits. That
is right for a guard against spending the last of a window and useless as a
stop, because the case a stop exists for -- an overnight run that must not
still be dispatching at nine the next morning -- is exactly the case where
the reading is healthy (the window reset in the night) or unknown (no
snapshot). A stop built on the reading fails open precisely when it is
needed, and leaves the operator no session and no alarm saying why. So the
clock alone decides, and the refusal is logged as `schedule stop worker
<stage> (<family>): clock HH:MM is outside the <start>-<end> dispatch
window (overnight.stop_outside: true)`, followed by the resolved reserve
rule and curfew state. **Only an explicitly armed curfew stops new workers
outside the window**, and `drain.sh start --ignore-reserve` can temporarily
override it as described below. A stage already in flight when the window
closes is never killed to enforce
this, and its verifier is not held by the resumed daytime reserve either: the
stage's `reserve_exempt` flag, stamped at worker-dispatch time whenever the
resolved window was `overnight` or a `--ignore-reserve` drain was active,
lets that one stage's verifier land regardless of the clock by the time it
is reaped. A stage whose worker started under the ordinary daytime reserve
carries no such exemption.

**Burning the daytime session is opt-in and self-expiring, via the existing
drain rather than a second switch.** `drain.sh start --ignore-reserve`
suspends the reserve (daytime or scheduled) for the life of that one drain
and no longer -- it is already the operator's declared, bounded "spend the
window down on purpose" verb, already self-expiring, already scoped. When
`window_reserve.overnight.stop_outside: true` arms a curfew, a `--hours` that
would still be running past the next occurrence of the overnight window's
end is refused at `start`, naming the
window: a drain must not outlive the permission it is spending against.
Without a curfew, the drain may outlive the percentage window; the existing
maximum drain duration still applies.

**What bounds the verbs is a short negative list, not an action enumeration.**
The recoverable actions do not need enumerating and the unrecoverable ones are
few. The governing distinction: a verb may change **what is recorded and
where**, never **what was asked for or whether it was met**. Anything in the
first class is auditable and revertible in git; anything in the second is the
record of intent, and a queue minder that can edit intent can make any stage
pass.

Forbidden, without exception: editing a card's acceptance criteria, objective
or specification (propose instead, in the `PROPOSED-AMENDMENT` form card 54
defined); verifying one's own dispatches; rewriting history, pushing
non-fast-forward, or moving a publish branch outward; lifting one's own spend
caps. A landing conflict is qualified rather than banned: an orchestration chat
may resolve one when the run's start prompt allows it, and the resolved tree is
then a new candidate that must earn a fresh verifier PASS. The tick never
resolves a conflict, and neither does a worker or a verifier. A dispatched
referee may change a frozen test only within `Amendment authority`, never with
the chat's wider discretion. The list is written once, in
`docs/proposals/orchestrator-role-review.md`, and binds whoever calls the
verbs.

Two of these are enforced mechanically rather than trusted to prose.
`pc_card_append` measures the card before writing and re-checks afterwards
that every previous byte is still an exact prefix, restoring the file and
refusing otherwise, so nothing that goes through `rebrief` or
`propose-amendment` can soften a criterion. `push` has no policy of its own
and does exactly what `git-push-check` says.

Rulings, approvals, parked proposals, re-briefs and fixer notes use the
same card commit. With either local publish guard pattern file and an
executable operator `pre-commit` hook, the controller checks the added
lines against the current branch tip. A finding or a guard that cannot
judge stops the commit. On a pass, Git commits in a clean worktree on
that branch. Otherwise, if the hook or both pattern files are absent,
Git commits in the primary checkout. The operator's hooks run in either
case. A refusal names the cause and points to
`state/logs/<stage-id>-leak-guard.log`, the only record of hook output.
See the card commit rules in `docs/dispatch-contract.md`.

**The verbs.** `scripts/phat-controller.sh <verb>`, also reached as
`autometta phat-controller <verb>`:

| Verb | What it does |
| --- | --- |
| `picture [<repo>\|--all]` | The mechanical triage picture as JSON, reporting observations under `signals` and never naming an action. |
| `preserve <repo> <stage>` | Preserves stranded work on a `wip/` branch and prints the commit. |
| `rebrief <repo> <stage> <file\|->` | Appends and commits a re-brief. Refuses one that does not cite the preserved commit. |
| `propose-amendment <repo> <stage> <file\|->` | Appends and commits a `PROPOSED-AMENDMENT`. Requeues nothing. |
| `requeue <repo> <stage>` | Runs `requeue-stage.sh`. |
| `attempts <show\|backfill> ...` | Reads or rebuilds the stage attempt ledger. |
| `recovery-report <repo> --since DATE` | Reports the first ten recorded failures since the date. |
| `repair-activity <repo> <stage> <claim\|takeover\|investigating\|fixing\|release> <plan.json> [owner]` | Records who is working a failure. |
| `recovery-plan <repo> <stage>` | Prints an episode-bound JSON decision form. |
| `fix <repo> <stage> [brief-file]` | Dispatches a fixer on the preserved commit. |
| `fix-collect <repo> <stage>` | Collects the finished fixer round. |
| `referee <repo> <stage> [trigger [verdict]]` | Dispatches a referee, or collects its ruling. |
| `referee-flags <repo> [--since TIME]` | Lists flagged rulings as JSON lines. |
| `reassess <repo> <stage> <json>` | Sends a preserved or repaired candidate to independent verification. |
| `resume-to-verifier <repo> <stage> [--accept-partial \| --dispatch-fault HALTED_AT]` | Resumes a passing envelope to its verifier. `--accept-partial` resumes a `partial` envelope (card 112). `--dispatch-fault` re-arms the verifier after a verifier route fault has been corrected, given the `halted_at` of that halt (see section (g)). |
| `stale-halt <repo>` | Clears a provably stale pause or halt. |
| `merge-awaiting <repo> [<stage>]` | Merges a conflict-free awaiting integration. |
| `smokes <repo> [<log-path>]` | Runs the repo's offline smokes. |
| `push <repo> <remote> <refspec>` | Pushes as `git-push-check` rules. |
| `queue-card <repo> <card-path>` | Adds a stage to the queue. |
| `escalate <repo> <reason> [--blocking]` | Records an escalation. |
| `journal <repo>` | Prints the decision journal. |
| `--print-mandate` | Prints the resolved mandate. |

The fixer, referee and reassessment verbs are the ones the tick's own
[fix loop](#fix-loop) calls; a chat holding the repair claim calls the same
ones by hand. The picture's signals are an alert status on a stage (`stalled`, `failed`,
`verifier_failed`), `integration_awaiting`, `repo_halted`, `repo_paused`,
`budget_overrun` (recorded spend or work ticks at a binding cap on an unhalted
repo), `operator_hold` (a hold that is held, scheduled or armed) and
`run_worktree_holds_uncommitted_work`. Exit codes
are `0` acted or nothing needed doing, `1` failed, `2` bad usage, `3` refused
or held. A `3` is a deliberate answer, not an error. The verbs that belonged
to the agent pass (`pass`, `inbox`, `inbox-reply`, `inbox-refuse`,
`transcript-for-decision`, `prune-transcripts`, `--print-seed`) are gone and
refuse with usage.

`preserve` covers the case card 54 missed. A stage that went `stalled`
because its worker exited without a dispatch envelope has no verifier artefact
to read a reason out of, and calling the preserved commit a verifier FAIL
would be untrue, so `preserve_failed_work` in `tick.sh` takes an optional
reason and label and the commit reads `wip(<stage>): attempt N, stalled:
worker_envelope_missing_after_exit`. The index-safe git surgery, the `state/`
exclusion and the append-only wip ref are the tick's, unchanged and not
duplicated.

**The decision journal.** Every mutating verb writes a `phase: "decision"`
line to `<repo>/state/phat-controller-journal.jsonl` **before** attempting
the action, then a `phase: "outcome"` line after, sharing a `decision_id`.
The ordering is the contract: a decision whose action is then refused by a
guard still leaves its decision line, because the journal records intent
rather than effects. Schema at `schemas/decision-journal.json`.

The journal is what a reviewer would need to reconstruct why a verb was called:
retrofitting that afterwards would mean reconstructing intent from effects,
which is not possible. Its `pass_id` field stays null unless
`AUTOMETTA_CONTROLLER_PASS_ID` tags a run of manual calls.

**The tick lock.** `preserve`, `pc_card_append` (so `rebrief` and
`propose-amendment`), `requeue`, `queue-card`, and the acting half of `push`
take `state/.tick.lock`, the same advisory lock `tick.sh` takes before it
touches a repo, before their git mutation and release it after. This
closes the concurrency hole an ad-hoc minder fell into on 2026-08-25: it
watched for stranded work and, seeing no live agent, preserved it to a wip
branch while the tick was mid-landing the same stage. "No live agent" is not
the same fact as "the tick is not mid-transaction", and the minder's commit
fast-forwarded onto `dev` carrying a `wip(...)` message with no author and
no `Autometta-*` trailers in place of the tick's own proper one: the work
was intact and the record of it was wrong. Every mutating verb now takes the
same lock the tick does: if it is held, the verb skips and says so in the
log and the journal (`held`, or `failed` where a decision line was already
open), never proceeds without it, and never breaks a lock it did not take:
a live holder is left alone; only `acquire_repo_lock`'s own stale-lock
reclaim (dead pid) touches an abandoned one.

**Escalating without blocking.** Two flavours, and choosing between them is
the whole judgement. A *blocking* escalation is `budget_halt` with reason
`controller-escalation`: `halted` is the signal every renderer (dashboard,
agent-ticker, alerts table) already reads, and a halted repo dispatches
nothing further until an operator clears it. It is correct only when carrying
on makes things worse: the same failure repeated past the mandate's
`same_remediation_without_progress_cap`, a provider asking for payment. A
*non-blocking* escalation is a loud log line plus a journal entry, and the
queue carries on. Both also write a shared escalation file and desktop
notification (see "Escalations" above), which is what the operator's
orchestration chat reads.

`git-push-check` returning `ASK` is the case that forces the split, and its
three verdicts read directly as a human-presence protocol: `PUSH` act, `ASK`
escalate and carry on with other work, `HOLD` stop and report. Blocking on
`ASK` would be the queue sitting still until morning waiting for an answer
nobody is awake to give.

**Offline proof.** `scripts/phat-controller-smoke.sh` runs every fixture with
no auth, network or provider dispatch: each verb, the journal's
decision-before-action ordering demonstrated by a refused action that still
leaves its decision line, the card-58 contract test replaying the evening of
2026-08-24, both directions of tick-lock contention, the 2026-08-25 race
replayed against the now-locked `preserve`, `resume-to-verifier`, and the
retired agent verbs refusing with usage.

## Operational entry points

The `autometta` CLI is the preferred operator surface:

| Command | What it does |
| --- | --- |
| `autometta init-host` | Initialise or refresh the controller home. |
| `autometta init <repo>` | Initialise host state if needed, subscribe one repo, and create its tmux viewer when `tmux` is available. `autometta subscribe` subscribes without the viewer. |
| `autometta refresh-repo <repo>`, `refresh-all-repos` | Refresh the vendored templates in one subscriber or all (`docs/dispatch-contract.md`, Pushing a release to the subscribers). |
| `autometta card-test REPO CARD` | Test a card before dispatch and write its receipt. |
| `autometta add-stage <repo> <card>` | Add a stage card to the repo queue. |
| `autometta prep-start CARD`, `prep-stop`, `prep-usage` | The passive preparation meter and its receipts; see below. |
| `autometta tick [--repair]` | Run one cron-safe controller tick or requeue stalled and failed stages (`--repair`, section (b)). |
| `autometta tick --reset-halt <repo-path>` | Reset halt counters for one enabled subscriber and retain any active spend halt (section (c)). |
| `autometta tick --reset-halt [--reset-tokens]` | Reset halt counters for all enabled subscribers, with an explicit option to clear current token spend (section (c)). |
| `autometta hold REPO [--at UTC \| --on-next-pause]`, `release REPO` | Set or lift an operator hold (section (c)). |
| `autometta schedule REPO --at UTC [--reason TEXT]` | Set or move a scheduled start for a repo (section (c)). |
| `autometta drain start\|status\|end` | The deliberate overnight run (`docs/dispatch-contract.md`, Drain mode). |
| `autometta wake <enable\|disable\|status\|acknowledge\|renew>` | Register and manage bounded idle wake-ups for a chat. |
| `autometta phat-controller <verb>` | The deterministic queue verbs (see (k)). `picture` prints the mechanical triage picture; `--print-mandate` prints the resolved mandate without acting. |
| `autometta status` | Print a read-only status table. |
| `autometta graph [--repo <repo>] [--json]` | Read-only dependency readiness (`docs/dependency-graph.md`). |
| `autometta attempts show\|backfill` | Read or rebuild a stage's attempt ledger. |
| `autometta failures (<repo> \| --fleet)`, `first-attempts <repo>` | Read-only failure and first-attempt reports. |
| `autometta cost-tolerance show [REPO] [--json]` | Show the cost tolerance setting and the caps in force (section (c)). |
| `autometta attach <repo>`, `detach` | Open, refresh or close the repo-scoped tmux viewer. |
| `autometta tui [repo]` | Open the full-screen run and history view. |
| `autometta dashboard [--repo <repo>] [--open] [--watch] [--serve]` | Regenerate the read-only browser dashboard (`docs/dashboard.md`). |
| `autometta panel <stage-id> [repo]` | Re-run a verifier panel without changing state (`docs/verifier-panel.md`). |
| `autometta retro-grade [--last N] [--dry-run]` | Re-grade recent completed stages under the current rubric (`docs/retro-grade.md`). |
| `autometta proposals <verb>`, `lessons match\|outcomes` | The harness proposals ledger and live lesson lookup (`docs/learning-log.md`). |
| `autometta auth status`, `auth check <family>` | Show and check the auth routes (`docs/setup.md`, section 7). |
| `autometta check-deps`, `check-build`, `--version` | Check dependencies, a stale Homebrew build, and which tree runs. |
| `autometta install-launchagent`, `uninstall-launchagent`, `install-homebrew-local` | Install or remove the tick's LaunchAgent, and rebuild the local Homebrew install. |

`autometta --help` prints the full usage with every flag.

For the day-to-day picture across chats and runs, [Cat Herdr](https://github.com/aw-pr/cat-herdr) is the recommended view (section (i)). `autometta attach`, `autometta tui` and `autometta dashboard` remain the detail views.

**The preparation meter measures and never interrupts.** `autometta prep-start CARD`, run in the target repository, records the card and the UTC start of card preparation. `autometta prep-stop` ends the interval, and so does a successful `add-stage` of the active card. `autometta prep-usage` turns that start and the named transcripts into a receipt. Since card 255 the meter is passive: it has no checkpoints, the session hooks deliver no preparation line, and nothing tells an author to stop or ask. Card-preparation notices no longer exist. `docs/cost-log.md` describes the receipts and the history kept of finished intervals.

The CLI delegates to these scripts:

- `scripts/tick.sh`: the cron entry point.
- `scripts/phat-controller.sh`: the queue verbs; sources `tick.sh` for its merge, teardown, preservation and state-write mechanics rather than duplicating them.
- `scripts/uninstall-launchagent-phat-controller.sh`: removes the retired controller LaunchAgent from a machine that still has one; safe when none is installed.
- `scripts/spawn-worker.sh`: helper invoked by `tick.sh` to dispatch one worker per the stage card.
- `scripts/spawn-verifier.sh`: helper invoked by `tick.sh` to dispatch the cross-family verifier.
- `scripts/budget.sh`: helper for reading and updating `state/budget.json` atomically.
- `scripts/init-host.sh`: one-time host controller setup.
- `scripts/subscribe-repo.sh`: per-repo subscription.
- `scripts/add-stage.sh`: idempotent queue insertion.
- `scripts/status.sh`: read-only operator status view.
- `scripts/attach.sh`: optional tmux viewer for status and tick logs. A detail view beside Cat Herdr, not a replacement for it.
- `scripts/reap-worktrees.sh`: per-repo sweep of run worktrees nobody came back for. Called after every tick; safe to run by hand with `--dry-run`.
- `scripts/state-branch-smoke.sh`: offline proof that a tick leaves `repo_root`'s HEAD alone and still snapshots its state.

The contract surface remains the state file, budget file, verifier handoff format, subscriber registry, and identity resolution. The CLI is convenience, not a separate state owner.

## Future scope

Items deferred beyond pass 2:

- Multi-machine federation. The current design is single-machine; if a second machine wants to subscribe to the same backlog, that is out of scope.
- Web control UI. The terminal side now exists: [Cat Herdr](https://github.com/aw-pr/cat-herdr), a separate terminal dashboard, is the recommended day-to-day view, with the built-in `autometta tui [repo]` as the detail view. `autometta dashboard` is a read-only browser page. A browser-based control surface, one that can act on the queue, remains downstream.
- Token estimation before dispatch. The current design enforces `token_cap_total` after the fact (per dispatched process). A pre-dispatch estimator is future scope. This is the residual gap card 31 could not close: `budget_gate_dispatch` guarantees the loop stops within one dispatch's spend of the cap, and nothing short of estimating a dispatch before spawning it can do better.
- Multi-language stage cards. Currently all cards and prompts are English; localisation is future scope.

## New decisions banked by this stage

Three genuinely new design decisions surfaced during this stage that were not previously in any memory entry. Each has a corresponding `memory/decision-*.md` entry committed in the same commit as this document:

1. `state/` directory per repo holds `state.yaml`, `budget.json`, and `verifiers/<stage-id>.json` (banked at `memory/decision-state-dir-per-repo.md`).
2. The tick loop runs as one process per cron fire, with no resident daemon and a singleton subscriber registry at `~/.autometta/`.
3. Four implementation parameters fixed by this design and surfaced by the stage-4 verifier re-brief: working branch `autometta/state`, repair entry point `autometta tick --repair`, per-fire cap config at `~/.autometta/config.yaml` (`max_per_fire`, still unread by any script), default stall grace factor 1.5x.
