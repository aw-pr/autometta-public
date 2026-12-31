# Autometta - Prompting Rehab

**Autometta lets solo developers queue coding tasks for Claude Code and Codex CLI to run overnight on one machine.** The aim is an unattended run you can trust, on the subscriptions you already pay for.

You freeze the acceptance test before work starts. One agent writes the code. The other runs the test outside the worker's sandbox. In the morning you can see what landed, what failed and how many tokens you used.

[![Licence: MIT](https://img.shields.io/badge/licence-MIT-238636)](LICENSE) ![Runtime: Bash 3.2+ and Python 3](https://img.shields.io/badge/runtime-Bash%203.2%2B%20%7C%20Python%203-2864AD)

[One card](#one-card) · [How it compares](#how-it-compares) · [How it works](#how-it-works) · [Evidence and limits](#evidence-and-limits) · [Get started](#get-started) · [Documentation](#documentation)

![Cat Herdr shows one overnight Autometta run of 16 cards. For each card, one model family writes the change and the other checks it. Some changes are rejected, repaired and checked again, a referee rules twice, and all 16 cards finish.](docs/images/demo-run.gif)

*A real overnight run in [Cat Herdr](https://github.com/aw-pr/cat-herdr), an optional terminal dashboard. This 82-second time-lapse covers 8 hours 20 minutes on 30 and 31 December 2026 and starts with the first of 16 cards already landed. The screens are as recorded. The caption line was added afterwards. [Still image](docs/images/dashboard.png)*

## Why bother

The interesting engineering problem starts when an agent says it is done. Did it fix the bug or change the test? Did the fix ever make it onto your branch?

Autometta keeps the brief, the frozen test, the verifier's verdict and the commit together. It checks the test's digest so the worker cannot quietly change what counts as a pass. Claude checks Codex, or Codex checks Claude. The worker cannot approve its own change.

## One card

Take one small card as an example. A comma in a place name puts half the address in the next CSV column.

| Artefact | `01-quote-commas` |
| --- | --- |
| Card | Keep a place name in one CSV field. Leave plain names alone. |
| Frozen test | `field("Bath, UK")` must return `"Bath, UK"` including the quotes. `field("York")` must return `York`. The first check fails on the starting code. |
| Worker | Quote fields containing a comma. |
| Verifier | **PASS**. Both checks pass with the original test unchanged. |
| Landed commit | `0b4cf41` · Keep a place name in one CSV field |

For a real run, see the [Logistic Mandelbrot case study](docs/case-study-logistic-mandelbrot.md). The verifier rejected a requirement the author had got wrong.

## How it compares

Spec-driven toolkits help you describe the change. Overnight runners keep a queue moving while you're away. Autometta does both and makes a separate model family check the result against the test you agreed up front. As of December 2026 it schedules work around subscription limits and records attempts, spend, disputes and mistakes in the harness itself.

That takes work. Writing and checking the cards costs tokens before the first line of code changes. The automated loop has a long list of dependencies and a user base of one. The [prior art notes](docs/prior-art.md) record the design research from May 2026.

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

The card is the brief for both roles. The worker returns a structured completion report (the envelope). The verifier checks the work against the card. The orchestrator owns the commit and integration. Git records who wrote, checked and integrated the change.

A short-lived script, the tick, runs under macOS launchd or Linux cron. It reads state, advances eligible work, records the result and exits. Two adjacent stages can overlap if they change separate files. By default a dependent stage waits for its prerequisite to land. [Stacked starts](docs/tick-loop.md) let a worker start earlier. Verification and landing stay in order.

- **FAIL.** The tick keeps the attempt. For implementation defects a fixer from the worker's family can repair it, within the card's round and token limits. A fresh verifier checks the repair.
- **Dispute.** A referee from the other family can order a fresh check or brief, correct a frozen test with proof the agreed meaning holds, or amend the card and flag the change where authorised. Unresolved decisions go to the operator.
- **PASS.** A change that cannot land cleanly waits at `awaiting integration`. A passing test alone tells you nothing about which branch has the fix.

Budget, quota and liveness checks limit the run. The tick handles mechanical recovery. Lifecycle hooks deliver decisions to the operator's chat, with optional batched, rate-limited wake-ups.

## How it learns

A failed run can expose a fault in Autometta itself. Since November 2026 those faults have gone into a proposals ledger. The old incident logs made it hard to see which ones anyone had acted on.

```mermaid
%%{init: {"flowchart": {"curve": "basis", "nodeSpacing": 30, "rankSpacing": 44, "padding": 12, "wrappingWidth": 240}}}%%
flowchart LR
  classDef store fill:#e9e9ec,stroke:#55585e,stroke-width:1.5px,color:#15171a
  classDef op fill:#dbe4f2,stroke:#3b5b8a,stroke-width:1.5px,color:#13213a
  classDef worker fill:#e4ecda,stroke:#5e7a3a,stroke-width:1.5px,color:#1e2b11
  classDef pass fill:#d4ead8,stroke:#2f7a46,stroke-width:2px,color:#0f3b1d

  RUN[("Runs<br/>halts · failed attempts · workarounds")]:::store
  PROP["Proposal<br/>one ledger line, with evidence"]:::op
  REVIEW["Review<br/>the operator decides"]:::op
  CARD["Stage card<br/>frozen test, red first"]:::op
  PAIR["Worker and verifier<br/>opposite families"]:::worker
  LAND["Landed<br/>proposal closed against the commit"]:::pass

  RUN --> PROP --> REVIEW --> CARD --> PAIR --> LAND
  LAND -.-> RUN
```

An orchestration chat records a halt, workaround or misleading check with one shell command and a link to the evidence. Verifiers can flag faults for the chat to record. Writing the entry costs no extra model turn and gives the harness no authority to change itself.

On a `review-due` notice, or when they choose, the operator checks for repeat incidents, merges duplicates and decides which fixes to approve. An approved card goes through the same frozen test and independent verification as any other change. The landing commit closes the proposal.

In the [first fortnight](docs/learning-log.md#the-first-fortnight), five of seven cards passed first time. Card 183 exhausted three attempts. The worker reported success three times and the verifier disagreed each time. The work was preserved. By 1 December 2026 the ledger held 267 entries, of which 209 still awaited review.

The ledger stays private. The [schema](schemas/proposals-ledger.json), [command](scripts/proposals.sh), [recording](skills/autometta-learning-log/SKILL.md) and [review](skills/autometta-weekly-review/SKILL.md) skills show how it works. The [learning log](docs/learning-log.md) explains the decisions and links to the cards.

## The bets

| Decision | What it buys and what it costs |
| --- | --- |
| Git and files | Ordinary tools can read cards, branches, state snapshots and commit trailers. Locking, file integrity and worktree ownership need explicit handling. |
| A contract first | The [seven steps](docs/dispatch-contract.md#the-seven-steps) work by hand. The scheduler automates them. |
| Separate model families | Even an independent verifier can share the worker's blind spot or accept a bad requirement. |
| A sandbox for the worker | Codex `workspace-write` limits what the worker can do. Check that the verifier has the access the test needs. |
| A scheduled tick | No resident model polls the queue. The machine has to stay awake and work can wait for the next tick. |
| A budget file | The loop stops or escalates at its limits. It checks spend per dispatch, so a single dispatch can still overshoot. |
| Explicit billing | Each repository can use a subscription, a metered API or a free local route. Check the route before dispatch. |

## How it got here

*Token-maxing is the gateway drug to AI psychosis.*

The stage card and acceptance command came from a fractal renderer. The tick, budget file and cross-family checks came from a retrieval project. The [design notes](docs/prior-art.md) trace the ideas behind the Git ledger, persistent agent identities, stall detection and the division of roles.

Three experiments ended up on the shelf. A [resident controller](docs/experiments/sdk-controller-postmortem.md) lost the restartability of a scheduled tick. The [worker SDK](docs/experiments/worker-sdk-postmortem.md) needed a wider sandbox to make its first tool call. We retired a terminal multiplexer once the [verifier SDK](docs/sdk-verifier.md) covered its job. The [release history](docs/history.md) follows the changes from the first dispatch contract to v1.3.0.

## What it taught us

On 15 August 2026 one repository spent **149 times its daily token cap**. Every stage passed. The daily reset wiped the evidence before breakfast. The check ran at the start of the tick, too far from the point of spend. It now runs when the tick starts a process, and the breach log survives the reset.

The [lessons](docs/lessons.md) cover the worker that died after 21 seconds, the missing space that killed every verifier, the tick that destroyed its own state and the limits of a sandbox pass. The [case study](docs/case-study-logistic-mandelbrot.md) explains why card review now checks what the verifier can actually run.

## Evidence and limits

As of 30 December 2026, one operator uses Autometta daily across several repositories. The v1.3.0 tag (27 December 2026) marks a stable contract, loop and operator tools. Team use and production readiness remain unproven.

**Overnight on 29 to 30 December 2026**, all 13 cards in a [Cat Herdr](https://github.com/aw-pr/cat-herdr) run landed. Four needed a second worker attempt, one after a network outage. Of five referee rulings, three were flagged for review. The orchestrator recorded five test re-freezes, including two updates to the digest of a test that another test depended on. The run log and receipts are private.

**Tests.** On 11 December 2026, 193 of 213 smoke tests passed. See [Development](#development) for the checks to run on a particular change.

| Evidence | What it shows |
| --- | --- |
| [Self-host stage cards](stage-cards/) and `Autometta-*` commit trailers | The loop built this repo with itself. Worked briefs, acceptance checks and role provenance for every landed stage. |
| [Logistic Mandelbrot case study](docs/case-study-logistic-mandelbrot.md) | On 17 July 2026 one creative brief became a five-stage product build in about 4.5 hours, including a 50-minute model outage. The verifier rejected one faulty requirement. Human visual polish and release followed. |
| [BENCH-005 lane reports](examples/benchmarks/bench-005/) | An external Swift refactor benchmark from May 2026. Both lanes exhausted their bounded attempts with acceptance still failing. The reports preserve the failures. |
| [Lessons](docs/lessons.md) and [contract smokes](#development) | Reproducible checks for lost state, broken argument handling, silent agent death and the budget overrun. |
| [Verifier bake-off](docs/verifier-bake-off.md) | On 24 August 2026, eight free-tier candidates were graded against ten benchmark stages. No free candidate exceeded 77% FAIL recall, so the free tier handles mechanical checks only. Availability has since changed. |

The case study shows that one project shipped. It tells us nothing about speed-up or return on investment. Neither external benchmark run passed.

Scope is **one human, one machine**. macOS is the reference platform with Linux via cron. No native Windows. WSL2 is untested. No team coordination, no SLA. The host has to be awake.

Provider behaviour has a shelf life. Local-model compatibility, SDK routes, prices and quota readings all depend on installed versions and account state. The [setup guide](docs/setup.md) carries the preflights. [Measurement shelf life](docs/measurement-shelf-life.md) explains how dated findings are kept honest. Codex chat delivery of wake-ups has been exercised. Live Claude idle resumption has not.

## Get started

If you're still working out what you want, stay in an interactive session. For a first trial, take one small change with a test you can run by hand. You can skip the scheduler.

**Try the contract by hand.** Read the [seven-step protocol](docs/dispatch-contract.md#the-seven-steps), fill in the [stage-card template](templates/stage-card.md) and walk the [orchestrator checklist](templates/orchestrator-checklist.md). Dispatch one worker, run acceptance outside its sandbox, then have a verifier from the other family inspect the result before you commit. Either family can orchestrate. No `scripts/`, no cron.

**Automate a queue.** The loop needs Bash 3.2+, Git, Python 3, `jq`, `yq`, both vendor CLIs, `agent-whoami`, `op-fetch` and the 1Password CLI. The external helpers come separately. The local installer needs Homebrew. The tmux integration is optional. Check the [dependency inventory](docs/machine-dependencies.md) first.

From this checkout on macOS:

```sh
scripts/install-homebrew-local.sh
autometta check-deps
autometta init /path/to/target-repo
git -C /path/to/target-repo status --short
```

`init` creates local configuration and state, registers the repo and installs or refreshes the machine's single fleet LaunchAgent, `com.autometta.tick.fleet`. Review the generated files, tracking policy, billing route and budget before queueing anything. Do not force-add ignored runtime state or the local manifest. The [runbook](docs/runbook.md) covers card review, queueing and scheduling. [Setup](docs/setup.md) covers the Linux cron path.

**Watch a run.** The recommended day-to-day view is [Cat Herdr](https://github.com/aw-pr/cat-herdr), a separate terminal dashboard for Claude Code and Codex sessions in tmux. Once it finds Autometta's home directory it adds the live and finished runs with their stage cards, alerts and notices, and it needs no configuration here. It needs tmux and `yq` version 4. Its README covers Linux and the optional extras.

```sh
brew install aw-pr/cat-herdr/cat-herdr
cat-herdr
```

![Cat Herdr listing two chats above an Autometta run unfolded into its stage cards](docs/images/cat-herdr-runs.png)

*Cat Herdr with demo sessions and a demo run, December 2026.*

The built-in views work without Cat Herdr. Use them for heartbeat flags, holds, pauses, drains, spend, fix-loop counters, tokens per dispatch, the fleet-watch digest and the tick log. [Observability](docs/observability.md#what-an-operator-now-has) says which view answers which question.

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

`docs/design/`, `docs/proposals/`, `docs/experiments/` and the dated incident records keep the reasoning and the results. A proposal is not evidence that a feature shipped. The [prior art](docs/prior-art.md) comparisons date from May 2026.

## Development

There is no application build or package manifest. The product is the contract, the templates, the agent skills and the shell and Python scaffolding under `scripts/`, exposed through `bin/autometta`. The contract tests are `scripts/*-smoke.sh`, with two more under `tests/`. A few provider integration checks need a configured host.

Start with the frozen-contract gate, then the offline smokes relevant to the change. For card preparation:

```sh
scripts/check-contract-test-gate.sh --worktree
scripts/card-template-fields-smoke.sh
scripts/card-lint-smoke.sh
```

Frozen assertions and their card digests stay together. A passing targeted smoke is evidence for that surface, not a claim that every provider route or historic stage has been re-run. Claude Code and Codex CLI share the same [agent brief](AGENTS.md) and the in-repo [memory contract](memory/README.md).

## Security and publication

Runtime records and session handoffs stay private. Stage cards, templates and tests are public review material. The [publish workflow](docs/PUBLISH-WORKFLOW.md) includes a leak audit of the incoming history and final tree, followed by human review and merge of the pull request.

## Licence

MIT. See [LICENSE](LICENSE).
