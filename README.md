# Autometta

**Token-maxing is the gateway drug to AI psychosis. Autometta is a lightweight YOLO pattern library for headless agent orchestration on a single machine without constant human oversight. Worker agents code against requirement cards, verified by cross-family agents: Codex verifies Claude, and vice versa.**

![Runtime](https://img.shields.io/badge/runtime-bash%203.2%2B%20%7C%20python%203-blue) ![License](https://img.shields.io/badge/license-MIT-green) ![Tests](https://img.shields.io/badge/tests-193%20of%20213%20smokes%20passing%20on%202026--12--11-yellow) ![Status](https://img.shields.io/badge/status-single--operator%20daily%20use-orange)

Autometta turns requirement cards into implemented, independently checked commits. It runs Claude Code and Codex CLI as worker and verifier pairs on one laptop. A cron-driven tick handles dispatch, budgets and recovery. The human writes the cards and takes the decisions the contract cannot.

The interesting engineering problem is not getting an agent to write code. It is what happens after the agent says it is done. Autometta separates implementation from acceptance, keeps failed attempts, and records who wrote, who checked and who integrated every change. You read the brief, the checks and the commit, not a chat summary.

[How it works](#how-it-works) · [How it learns](#how-it-learns) · [The bets](#the-bets) · [How it got here](#how-it-got-here) · [What it taught us](#what-it-taught-us) · [Evidence and limits](#evidence-and-limits) · [Get started](#get-started) · [Documentation](#documentation)

![Autometta fleet dashboard showing repository activity and spend](docs/images/dashboard.png)

*An earlier fleet run. The current dashboard adds repository selection, stage-card click-through and separate views of per-role usage and the shared subscription allowance. See the [dashboard guide](docs/dashboard.md).*

## Why bother

Faster code generation does not shrink the work. It moves it to specifying, checking and integrating. Autometta makes those three jobs explicit before anything is dispatched.

- **Define done first.** Each card names its deliverables, constraints, acceptance criteria, worker and verifier. The acceptance test can be frozen with a digest, so the worker cannot rewrite the test to fit its output.
- **Separate delivery from approval.** The worker's completion envelope triggers verification. A verifier from the other model family runs the criteria outside the worker's sandbox. A worker cannot approve its own change.
- **Bound the autonomy.** Budget files, quota admission and liveness checks decide when the loop stops. Failed work is kept for inspection. Anything the tick cannot decide becomes an escalation for a human.
- **Leave a trail.** Stage cards, frozen assertions, verifier artefacts and role-attributed commit trailers connect intent to code. Cost logs and first-attempt rates show where the process wastes effort.

If you run engineering teams, this is what delegated AI delivery looks like when it has to stop on its own and explain itself afterwards. If you are an engineer, it is bash, Markdown, JSON, YAML and git, with no hosted orchestration dependency.

## How it works

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 36, "rankSpacing": 56, "padding": 14, "wrappingWidth": 320}}}%%
flowchart LR
  classDef store fill:#e9e9ec,stroke:#55585e,stroke-width:1.5px,color:#15171a
  classDef op fill:#dbe4f2,stroke:#3b5b8a,stroke-width:1.5px,color:#13213a
  classDef worker fill:#e4ecda,stroke:#5e7a3a,stroke-width:1.5px,color:#1e2b11
  classDef verifier fill:#f4e7cf,stroke:#9a6b1f,stroke-width:1.5px,color:#3a2808
  classDef pass fill:#d4ead8,stroke:#2f7a46,stroke-width:2px,color:#0f3b1d
  classDef fail fill:#f2d9d7,stroke:#a3352e,stroke-width:2px,color:#4a1210

  STATE[("git state store<br/>state.yaml · budget.json")]:::store
  CARD["Stage card<br/>scope · acceptance · budget"]:::op

  subgraph TICK["Tick · cron or launchd · read state, one transition, exit"]
    direction LR
    W["Worker · family A<br/>sandboxed run worktree"]:::worker
    ENV["Completion<br/>envelope"]:::worker
    V["Verifier · family B<br/>acceptance outside the sandbox"]:::verifier
    W --> ENV --> V
  end

  LAND["PASS<br/>commit with role trailers<br/>land or await integration"]:::pass
  KEEP["FAIL<br/>preserve the attempt<br/>fix loop, referee, then operator"]:::fail

  STATE --> CARD --> W
  V --> LAND
  V --> KEEP
```

The card is the brief for both roles. The worker implements inside its declared permissions and returns a structured envelope. The verifier checks the tree against the card and its frozen assertions. The orchestrator owns the commit and the decision to integrate.

The automated layer is a short-lived tick run by macOS launchd or Linux cron. It reads state, advances whatever is eligible, records the result and exits. Two adjacent stages may overlap when their declared path claims are disjoint; verification and landing stay ordered. A stage that depends on earlier code waits until that code is on its dispatch base.

A FAIL is not the end of a stage either. When every failed criterion is an implementation defect, the tick opens a bounded fix loop: a fixer from the worker's family repairs the preserved attempt, the tick collects its work as one commit, and a fresh verifier judges it, within the card's round limit and token allowance. A dispute about the card or its test, or a loop that stops making progress, goes to a referee from the other family. The referee can order a re-verification or a re-brief, correct a frozen test with proof that the approved meaning is unchanged, or amend the card and flag the change where the card allows it. Only what neither can settle reaches the operator.

A verifier PASS is not the same as integration. If a run branch cannot land cleanly the work waits as `awaiting integration` for the operator. Mechanical recovery is the tick's job. Decisions go to the operator's orchestration chat through lifecycle hooks, with optional idle wake-ups that are batched and rate-limited. There is no scheduled controller agent; that experiment is covered below.

## How it learns

A run that goes wrong usually says something about the harness, not only about the card. Those lessons used to sit in prose incident logs, where nothing could list them or tell which had been acted on. Since November 2026 they go through a loop of their own, built from the same parts as everything else.

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 30, "rankSpacing": 44, "padding": 12, "wrappingWidth": 240}}}%%
flowchart LR
  classDef store fill:#e9e9ec,stroke:#55585e,stroke-width:1.5px,color:#15171a
  classDef op fill:#dbe4f2,stroke:#3b5b8a,stroke-width:1.5px,color:#13213a
  classDef worker fill:#e4ecda,stroke:#5e7a3a,stroke-width:1.5px,color:#1e2b11
  classDef pass fill:#d4ead8,stroke:#2f7a46,stroke-width:2px,color:#0f3b1d

  RUN[("Runs<br/>halts · failed attempts · workarounds")]:::store
  PROP["Proposal<br/>one ledger line, with evidence"]:::op
  REVIEW["Weekly review<br/>the operator decides"]:::op
  CARD["Stage card<br/>frozen test, red first"]:::op
  PAIR["Worker and verifier<br/>opposite families"]:::worker
  LAND["Landed<br/>proposal closed against the commit"]:::pass

  RUN --> PROP --> REVIEW --> CARD --> PAIR --> LAND
  LAND -.-> RUN
```

1. **Record.** While a run is in flight, any orchestration chat that meets a halt, a harness-caused failure, a workaround or a check that lied writes one line to the proposals ledger, citing evidence a reviewer can open. A verifier that notices a harness defect flags it in its report and the chat lifts it across. Recording is one shell command and no model turn. Nothing acts on a proposal when it is written.
2. **Review.** On a `review-due` notice or at the operator's request, the chat groups duplicates and checks whether the mechanism recurred. The operator decides which proposals to approve. Only an approval recorded with the operator's own words lets one become a card.
3. **Run.** An approved change is a stage card like any other: a contract test frozen before dispatch and proven red, a worker in one family, a verifier in the other. When it lands, the proposal is closed against the commit.

The harness is not allowed to edit itself. It writes down what it noticed, a human chooses, and the change then has to pass the same gate as any other work.

The ledger opened on 2026-11-08. Two weeks in, on 2026-11-22:

| Proposals | Count |
| --- | --- |
| Recorded | 91 |
| Merged into another proposal as the same cause | 11 |
| Landed | 13: nine through seven stage cards, four as direct fixes the operator approved in chat |
| Rejected | 0 |
| Still open | 67 |

By 1 December the ledger held 267 proposals: 28 landed, 13 carded, 12 merged, 2 dismissed and 209 still awaiting review.

Two approval rounds have gone all the way round. On 18 November six proposals became [cards 175 to 178](stage-cards/) and all four had landed within two hours. On 22 November three more became cards 179 to 181 and landed in a little over an hour. They fixed things the loop had got wrong about itself: usage from an interrupted dispatch that went uncounted, a verifier's finish time taken from the verifier's own clock, a card's explicit serial flag ignored once it also declared path claims, budget headroom that nobody checked before queueing a batch.

It was not clean. Five of the seven cards passed verification at the first attempt. Card 177 was rejected once by its verifier and card 180 twice before it landed on the third attempt. Another harness card from the same week, 183, reached the three-attempt limit with three worker passes and three independent rejections, and is parked with the work preserved. With 67 items undecided, recording is running well ahead of review, and two weeks is too short to say whether the fixed mechanisms stay fixed.

The ledger file stays in the private working repo. The [schema](schemas/proposals-ledger.json), the [command](scripts/proposals.sh), the [recording](skills/autometta-learning-log/SKILL.md) and [review](skills/autometta-weekly-review/SKILL.md) skills and every resulting card and commit are public, and each card names the proposal it answers. The [learning log](docs/learning-log.md) has the design, including why there is no automatic probe step.

## The bets

Made early, on purpose, and unchanged since.

| Bet | Why, and what it costs |
| --- | --- |
| **Git and files as the state store** | Cards, run branches, state snapshots and commit trailers are readable with ordinary tools. In exchange, file integrity, locking and worktree ownership all need explicit handling. |
| **A contract before a scheduler** | The seven-step dispatch protocol works by hand. The loop automates the same boundaries rather than inventing a second delivery process. |
| **Cross-family verification** | Claude checks Codex, or Codex checks Claude. Authorship and judgement are separated. It is not a guarantee against a bad requirement or an error both models share. |
| **The sandbox is the role boundary** | Codex `workspace-write` limits worker permissions. Worker self-checks do not replace independent acceptance; checks needing wider access require an explicitly equipped verifier seat. |
| **Cron plus tick, not a daemon** | No resident model is paid to poll a queue. Scheduling latency and a laptop that has to stay awake are the price of a single-machine design. |
| **A budget file, not retries** | The loop halts or escalates rather than backing off. Caps are enforced per dispatched process, so one dispatch of overshoot is the floor. |
| **Explicit billing routes** | Subscription, metered API and free local routes are chosen per repo. Every dispatch sanitises inherited credentials, so a stray key cannot silently move you to API billing. |

The [dispatch contract](docs/dispatch-contract.md), [tick-loop design](docs/tick-loop.md) and [lessons](docs/lessons.md) carry the reasoning and the failure modes behind each row.

## How it got here

Autometta did not start from a blank page. It packages two earlier projects: a dispatch contract from a fractal-rendering side project (the stage card, the acceptance command, the headless gotchas) and the cron tick, budget file and cross-family verification protocol from an agentic RAG build. Steve Yegge's Gas Town supplied three patterns taken verbatim (git-backed ledger, persistent agent identity, stall detection as a first-class state); Aider's architect/coder split supplied the role taxonomy.

The release history records how the contract grew:

| Date | Autometta |
| --- | --- |
| 2026-05 | v0.1.0: dispatch contract, tick loop and unattended launchd path |
| 2026-08 | v0.2.0: TUI, pipeline pairs, stale-build warning and verifier bake-off |
| 2026-09 | v1.0.0: typed fact ledger, guarded SDK verifier route, frozen card assertions and network preflight |
| 2026-10 | v1.1.0: model-scoped reserve, live agent progress, stage dependency graph and Codex admission below full usage |
| 2026-12 | v1.2.0: bounded fix loop with a fixer and a referee, attempt ledger, stacked starts, seat checks and a learning loop for the harness itself |
| 2026-12 | v1.3.0: operator holds, a one-day budget, card-test before dispatch, wake-up leases and run slots, scheduled starts and fleet start-up |

Since v1.1.0, in v1.2.0:

- **Controller retired.** The scheduled controller agent is gone. Lifecycle notices and bounded native wake-ups replace it.
- **Card quality.** Card lint, a first-attempt rate, and the card-review and oracle skills.
- **One tick agent per machine**, instead of one per repo.
- **A learning loop.** Harness lessons go to a proposals ledger and are decided at a weekly review. See [How it learns](#how-it-learns).
- **Failing closed.** An unreadable budget file refuses that repo's dispatch. An unknown Claude quota reading holds Claude dispatch. A provider limit that lands mid-run pins the work on a branch before the stage is rewound. An interrupted dispatch is charged once.
- **Spend, before and after.** A headroom report at card preparation compares the card and batch estimates with the remaining budget. The dashboard, TUI and ticker show the running dispatch's spend against a typical one. A run summary can be rendered at a finish or a halt.
- **Unattended runs.** The `yolo` skill attends a queued run with the operator away: caps and a stop time agreed up front, a hard stop at a stage's agreed attempt ceiling (ten by default), and a decision log to read in the morning.
- **A fix loop and a referee.** An implementation FAIL gets bounded repair rounds from a fixer, each judged by a fresh verifier, and what the loop cannot settle goes to a referee from the other family before it reaches the operator. Every FAIL verdict names its failure class, and a candidate that fails the contract check fails its attempt instead of halting the repo. A per-stage attempt ledger records every attempt, fixer round and the stage's total tokens, and the dashboard and TUI show them.
- **Stacked starts.** A card that opts in can start its worker while its one unlanded prerequisite is still being verified. It is verified and landed only after that prerequisite lands, and a prerequisite that fails holds it without counting a failure.
- **Advice and seats.** Relevant lessons are shown at carding and dispatch, and each dispatch records which it was shown. Card lint notes a low-tier worker on a harness-core card. The tick reads Claude quota from Claude Code itself when the exported reading is stale or missing, and queue insertion and verifier hand-offs wake the fleet tick.
- **Fleet attendance.** The `watch-the-watchers` skill puts one master chat above the per-repo chats. A read-only script, `scripts/fleet-watch.sh`, prints the fleet on one screen with a digest over the signals that wait for someone, so the chat spends a turn only when that digest moves. It covers a repo whose own chat has gone deaf and brings the operator decisions, not events.

Since v1.2.0, in v1.3.0:

- **An operator hold.** `autometta hold REPO` stops one repo from starting new work now, at a set UTC time or at the next pause, and lets running work finish. `autometta release REPO` lifts it.
- **A budget that means one day.** The budget file counts tokens and ticks for one UTC calendar day and enforces what it says. The budget file's wall-clock cap is gone; a stage's own time limit is unchanged.
- **Test the card before dispatch.** `autometta card-test` replays a committed card in a disposable clone: strict lint, the contract gate, the frozen test proven red on its base, and every declared check. The passive preparation meter records the start for an admission receipt. Card lint applies the same admission rules as the queue.
- **Fix-loop follow-ups.** The round ceiling counts the attempts already spent. The reaper leaves a run worktree alone while its fix loop is open. The tick says why no fix loop opened, and a fixer's disputed evidence is kept. The dashboard shows overall attempts and fix-loop rounds as two columns, and an Active queue filter cuts the stage table down to the current run's work.
- **Wake-up leases.** A wake-up registration lasts 48 hours as standard. The operator can set a different end and one verb renews every live owner. Each chat has its own routine wake allowance, and a held routine wake shows in the fleet picture.
- **Hermetic smokes.** The offline suite gives each smoke its own throwaway controller home and fails any smoke that changes the Git config of the checkout it runs from. The contract gate refuses a frozen block with no end marker.
- **Fleet start-up.** The `autometta-fleet-run` skill and `scripts/fleet-spinup.sh` start or reconnect one orchestration chat per subscriber and hand the fleet watch to the chat that asked. They call the operator's own tmux launchers, which are not in this repo; [setup](docs/setup.md#optional-launchers-for-fleet-start-up) gives the contract a replacement has to meet.
- **Lessons for orchestration chats.** A chat running a queue is shown the lessons tagged for orchestration as they are recorded, not only the ones matched to a card.
- **Shorter pauses.** A provider limit refusal pauses the repo to the reset the provider states. Where the refusal gives none, the pause runs to the reset in a fresh quota reading, and where that is missing too it lasts one hour. A reserve pause ends on the first fresh reading that shows its window back outside the reserve. A quota hold holds the card and not the repo: the tick starts a later card that is admissible, and pauses only when none is.
- **Card preparation.** Card review pins the baselines it checked. A card can declare a known worker-seat gap so `card-test` records it instead of failing. Dispatch flags a card whose text changed after it was queued. Preparation starts through the configured checkout and names the launcher revision, and the preparation meter measures without interrupting. A two-week preparation trial began on 2026-12-08.
- **Cost tolerance.** `autometta cost-tolerance show` prints the selected profile (`low`, `medium` or `high`, default `high`) beside the caps in force. It is read-only: no gate enforces the profile yet.

Three experiments closed against adoption on the way. A resident SDK controller lost to cron plus tick: the SDK session could not create its own session directory inside the sandbox, and a resident process gives up restartability and outside observation for nothing. A worker SDK route was tried and parked: it could not reach its first tool call without widening the very scope the sandbox exists to hold. A terminal multiplexer was retired once the SDK transport covered what it was probing. The postmortems are under `docs/experiments/`. The SDK survives in one seat, the verifier, with a route guard: the raw Claude API SDK returns 429 on a subscription token while `claude -p` answers on the same one, so that pairing is sent back to the CLI (see [SDK verifiers](docs/sdk-verifier.md)). The bets did not change; the passes since v0.1 have been about making the loop remember what it learnt and refuse to lie about what it checked.

## What it taught us

The [lessons](docs/lessons.md) file records twenty-three headless gotchas, each with the incident, the failure mode and the fix. The ones worth knowing before your first overnight run:

- **The only safety failed silently while everything looked green.** The budget cap was checked once per tick, not at the point of spend. One repo burned 149 times its token cap in a day, every stage passed, the work was good, and the daily reset zeroed the evidence by morning. The cap now guards the spawn and a breach log survives the reset. A safety belongs at the action it guards, not at the top of the loop that eventually performs it.
- **A worker can die at 21 seconds and leave a zero-byte log.** A Claude worker in a subshell got SIGHUP when the launchd tick exited. Codex, with no subshell, was fine. Fix is `disown` plus `AbandonProcessGroup`, and the heartbeat now treats a silent log as a stall.
- **A missing space killed every verifier.** `IFS` without a space turned an intended word split into a no-op, so `--effort high` reached the CLI as one option name and burned all three retries per card. Multi-token arguments travel in arrays.
- **A tick can destroy its own state.** `state.yaml` was gitignored, the backup `git add` was a silent no-op, and a degenerate write could replace the only copy with an empty stub. The tick now keeps a rolling backup and snapshots state through a throwaway index.
- **A sandbox pass can be a lie.** A worker that appears to pass acceptance inside `workspace-write` may be reporting side-effects it could not perform. That accident became the role boundary rather than a bug to patch.
- **A criterion the verifier cannot satisfy fails exactly like broken code.** The case study's one rejection came from a card that asked for something the verifier's seat could not check. Card review now includes a seat check before anything is queued.

## Evidence and limits

One operator runs this daily across several repositories. The latest tag is v1.3.0, on the publish of 2026-12-27. The tag means the contract, loop and operator surfaces are stable. It does not mean teams or production.

| Evidence | What it shows |
| --- | --- |
| [Self-host stage cards](stage-cards/) and `Autometta-*` commit trailers | The loop built this repo with itself. Worked briefs, acceptance checks and role provenance for every landed stage. |
| [Logistic Mandelbrot case study](docs/case-study-logistic-mandelbrot.md) | One creative brief became a five-stage product build in about 4.5 hours, including a 50-minute model outage. The verifier rejected one faulty requirement; human visual polish and release followed. |
| [BENCH-005 lane reports](examples/benchmarks/bench-005/) | A formal external Swift refactor benchmark. Both lanes exhausted their bounded attempts with acceptance still failing. Failure evidence, not a productivity claim. |
| [Lessons](docs/lessons.md) and [contract smokes](#development) | Reproducible checks for lost state, broken argument handling, silent agent death and the budget overrun. |
| [Verifier bake-off](docs/verifier-bake-off.md) | Eight free-tier candidates graded against ten benchmark stages. No free candidate exceeded 77% FAIL recall, so the free tier handles mechanical checks only. Dated, not a current model recommendation. |

The case study shows the workflow working. It does not establish a speed-up or a return on investment. There is no green result from the external benchmark yet.

Scope is **one human, one machine**. macOS is the reference platform with Linux via cron. No native Windows; WSL2 is untested. No team coordination, no SLA. The host has to be awake.

Provider behaviour has a shelf life. Local-model compatibility, SDK routes, prices and quota readings all depend on installed versions and account state. The [setup guide](docs/setup.md) carries the preflights; [measurement shelf life](docs/measurement-shelf-life.md) explains how dated findings are kept honest. Codex chat delivery of wake-ups has been exercised; live Claude idle resumption has not.

## Get started

Use Autometta when the task has a clear acceptance condition and splits into bounded stages. Exploratory work with no definition of done belongs in a normal interactive session first.

**Try the contract by hand.** Read the [seven-step protocol](docs/dispatch-contract.md#the-seven-steps), fill in the [stage-card template](templates/stage-card.md) and walk the [orchestrator checklist](templates/orchestrator-checklist.md). Dispatch one worker, run acceptance outside its sandbox, then have a verifier from the other family inspect the result before you commit. Either family can orchestrate. No `scripts/`, no cron.

**Automate a queue.** The loop needs Bash 3.2+, Git, Python 3, `jq`, `yq`, both vendor CLIs, `agent-whoami`, `op-fetch` and the 1Password CLI. The helper scripts and credentials do not arrive with this clone. Homebrew is needed for the local installer; tmux is optional. Check the [dependency inventory](docs/machine-dependencies.md) first.

From this checkout on macOS:

```sh
scripts/install-homebrew-local.sh
autometta check-deps
autometta init /path/to/target-repo
git -C /path/to/target-repo status --short
```

`init` creates local configuration and state, registers the repo and installs or refreshes the machine's single fleet LaunchAgent, `com.autometta.tick.fleet`. Review the generated files, tracking policy, auth and budget before queueing anything. Do not force-add ignored runtime state or the local manifest. The [runbook](docs/runbook.md) covers card review, queueing and scheduling; [setup](docs/setup.md) covers the Linux cron path.

Check the billing route for each family before dispatching:

```sh
autometta auth status
autometta auth check codex
autometta auth check claude
```

Watch a run. The recommended day-to-day view is [Cat Herdr](https://github.com/aw-pr/cat-herdr), a separate terminal dashboard for Claude Code and Codex sessions in tmux. Once it finds Autometta's home directory it adds the live and finished runs with their stage cards, alerts and notices, and it needs no configuration here. It needs tmux and `yq` version 4; its README covers Linux and the optional extras.

```sh
brew install aw-pr/cat-herdr/cat-herdr
cat-herdr
```

![Cat Herdr listing two chats above an Autometta run unfolded into its stage cards](docs/images/cat-herdr-runs.png)

*Cat Herdr with demo sessions and a demo run.*

The built-in views need nothing beyond this repo and are the only surface on a machine without Cat Herdr. They also carry the detail it does not show: heartbeat flags, hold, pause and drain rows, spend and cost, fix-loop counters, per-dispatch tokens, the fleet-watch digest and the tick log. [Observability](docs/observability.md#what-an-operator-now-has) says which view answers which question.

```sh
autometta status
autometta graph --repo /path/to/target-repo
autometta tui /path/to/target-repo
autometta attach /path/to/target-repo
autometta dashboard --open
```

After updating this checkout, rerun `scripts/install-homebrew-local.sh`, then `autometta --version` and `autometta check-build`. Pulling source or `brew update` alone does not refresh the installed toolchain. See [deployment](docs/deployment.md) for subscriber refresh and build provenance.

## Documentation

| You want to | Start here |
| --- | --- |
| Assess the design | [Philosophy](docs/philosophy.md), [dispatch contract](docs/dispatch-contract.md), [tick loop](docs/tick-loop.md) |
| Inspect the evidence | [Case study](docs/case-study-logistic-mandelbrot.md), [stage cards](stage-cards/), [benchmark reports](examples/benchmarks/bench-005/), [lessons](docs/lessons.md) |
| Adopt and operate it | [Runbook](docs/runbook.md), [setup](docs/setup.md), [command manual](MANUAL.md), [deployment](docs/deployment.md) |
| Understand acceptance and ordering | [Verification](docs/verification.md), [worker envelope](docs/dispatch-envelope.md), [dependency graph](docs/dependency-graph.md) |
| Watch health and spend | [Observability](docs/observability.md), [dashboard](docs/dashboard.md), [cost log](docs/cost-log.md), [budget drains](docs/budget.md), [remote monitoring](docs/remote-monitoring.md) and its [scheduled routines](docs/scheduled-routines.md) |
| Extend verification or shared memory | [SDK verifiers](docs/sdk-verifier.md), [verifier panel](docs/verifier-panel.md), [fact ledger](docs/fact-ledger.md), [learning log](docs/learning-log.md), [graph engineering](docs/graph-engineering.md), [retro-grade](docs/retro-grade.md) |

`docs/design/`, `docs/proposals/`, `docs/experiments/` and the dated incident records keep the reasoning and the results. A proposal is not evidence that a feature shipped. The vendor comparisons in [prior art](docs/prior-art.md) are context, not buying advice.

## Development

There is no application build or package manifest. The product is the contract, the templates, the agent skills and the shell and Python scaffolding under `scripts/`, exposed through `bin/autometta`. The contract tests are `scripts/*-smoke.sh`, with two more under `tests/`; a few provider integration checks need credentials or a configured host.

Start with the frozen-contract gate, then the offline smokes relevant to the change. For card preparation:

```sh
scripts/check-contract-test-gate.sh --worktree
scripts/card-template-fields-smoke.sh
scripts/card-lint-smoke.sh
```

Frozen assertions and their card digests stay together. A passing targeted smoke is evidence for that surface, not a claim that every provider route or historic stage has been re-run. Claude Code and Codex CLI share the same [agent brief](AGENTS.md) and the in-repo [memory contract](memory/README.md).

## Security and publication

Credentials and machine settings live in ignored local files or the secret manager. Runtime records stay local. Stage cards, templates and tests are public review material; private session handoffs and run records are kept off the curated public head.

Publication goes through a guarded PR with a leak audit over the incoming history as well as the final tree. A human reviews and merges. See [billing setup](docs/setup.md#7-auth-routes-subscription-api-key-and-free) and the [publish workflow](docs/PUBLISH-WORKFLOW.md).

## Licence

MIT. See [LICENSE](LICENSE).
