# The dispatch contract

This is the load-bearing document for Autometta pass 1. It describes the protocol by which an orchestrator dispatches one unit of work to one worker, with one verifier checking the result, and the orchestrator integrating. Everything else in pass 1 (the templates, the examples, the self-host plan) is an instance of this contract.

Two roles operate it: the tick, which dispatches, verifies, lands and does the mechanical recovery, and the operator's orchestration chat, which writes cards and works the escalations the tick leaves in the escalations folder. There is no scheduled controller agent (`docs/proposals/controller-retired.md`); "the orchestrator" in this document is that chat, or the tick acting for it.

The contract is family-agnostic. The same shape works for a Claude Code worker, a Codex CLI worker, or any future CLI worker. Where a step is genuinely family-specific, it is called out under a family-specific notes heading rather than hard-coded into the protocol.

## Contract version

**Contract version: 7** (2026-12-08).

A change to the shape of the contract is a versioned decision, so the shape carries a number and a reason. Anything that alters what the roles owe each other, what a stage card must carry, or the set of states a stage can be in, bumps it. Wording, examples and typo fixes do not.

| Version | Date | What changed |
|---|---|---|
| 1 | up to 2026-08-23 | The seven steps, contract tests, the pass-2 stage lifecycle with `pending, in_progress, completed, failed, stalled, verifier_failed`. Unnumbered at the time; recorded here as the shape everything before card 43 was written against. |
| 2 | 2026-08-24 | Adds the terminal `superseded` stage status: a card an operator has decided should not run, which is not a failure. See [Stage statuses](#stage-statuses). |
| 3 | 2026-09-06 | Requires every new card to declare path claims or explicit serial dispatch, and replaces the repository-wide pairing failure latch with per-stage attributed failure history. See [Pipeline pairing](#pipeline-pairing). |
| 4 | 2026-11-30 | Adds the fixer role and a separately counted round of repair on a preserved commit. |
| 5 | 2026-11-30 | The tick can dispatch and collect fixers in a bounded fix loop and send each accepted candidate to a fresh verifier. |
| 6 | 2026-12-01 | A cross-family referee rules on unresolved failures. Changes to the contract require an operator flag and independent verification. |
| 7 | 2026-12-08 | A criterion's verdict may also be `NOT JUDGED`, which blocks an overall PASS in a single verifier report, or `OPERATOR`, for a criterion the card assigns to the operator with the new `Operator criteria` line. Recorded here by card 401. See [Verdict values](verification.md#verdict-values). |

Version 2 is additive. A `state.yaml` written against version 1 validates and ticks identically under version 2; there is no migration step.

Version 3 tightens queue-time validation for new cards. Historic queued cards
without claims remain serial, and existing state needs no migration.

Version 7 is additive. A card without an `Operator criteria` line, and a report with only `PASS` and `FAIL` verdicts, mean what they did under version 6. There is no migration step.

## Why a contract, and not a framework

In Autometta the worker is a CLI subprocess and the state lives on the
filesystem. The dispatch contract is prose plus templates: each step maps to
a Markdown file you can read, edit and commit. The manual pass-1 protocol
requires no Autometta loop installation or hosted service. Pass 2 adds the
CLI and shell/Python scheduling scaffold described below.

## The seven steps

The protocol runs in this order. Each step has one owner and one deliverable. If a step is skipped, the next step is operating on a weaker contract than it expects.

```
1. Stage card authoring         (orchestrator -> card on disk)
2. Worker prompt assembly       (orchestrator -> prompt that references the card)
3. Worker dispatch and sandbox  (worker -> deliverables inside the sandbox)
4. Acceptance command           (verifier -> pass/fail signal)
5. Verifier handoff             (verifier -> report consumed by orchestrator)
6. Orchestrator integration     (orchestrator -> diff read and reconciled)
7. Commit                       (orchestrator -> audit trail in git)
```

### Step 1: Stage card authoring

The orchestrator authors a stage card from `templates/stage-card.md` and writes it to a path that will survive the dispatch. Stage cards live in `stage-cards/` at the repository root in Autometta and its subscribers.

The card is the brief. It names the worker, names the verifier, lists inputs, lists deliverables, lists constraints, lists acceptance criteria, lists what is out of scope, and states a wall-clock budget. Anything the worker needs to know that is not in the card is a contract violation.

The card path is the prompt. The worker is told one path; it reads that one file; it acts on it. There is no out-of-band channel.

Before dispatch, the orchestrator runs `templates/orchestrator-checklist.md` against the card. Every item is a load-bearing check; skipping any one is the source of most failed stages.

Every queued card must also state its scheduling choice. It either declares
repo-relative `Path claims` and is eligible for pairing, or carries the exact
line `- **Dispatch:** serial`. `add-stage.sh` refuses a new card that declares
neither. A dependency card (`Depends on`) may opt in to overlap with
`- **Dispatch:** pipeline` plus claims; see `docs/dependency-graph.md`. Historic
queued cards without claims remain serial and are not rewritten.

Beyond the worker, verifier, branches and budget, the template carries the
metadata lines below. Most are optional and omitted unless the card needs
them; the template itself writes `Recovery attempts`, `Recovery attempt`,
`Verifier panel` and `Spend basis` on every new card.
`templates/stage-card.md` holds the authoritative wording.

| Line | When the line is absent | What it does |
|---|---|---|
| `Fixer` | The worker | Names the fixer for the fix loop. Must use the worker's family. |
| `Fixer effort` | `medium` | Reasoning effort for the fixer. |
| `Referee` | The frontier model in the other family from the fixer | Names the referee. |
| `Referee effort` | `high` | Reasoning effort for the referee. |
| `Amendment authority` | `decide-and-flag` | `decide-and-flag` or `park`. The stricter of the card and run settings applies. See [Referee rulings](#referee-rulings). |
| `Worker effort`, `Verifier effort` | The CLI or transport default | `low`, `medium` or `high`. |
| `Effort approved` | None | Quotes the operator's request. Required for `max` and for `xhigh` unless the operator has enabled [strong seating](#strong-seating). |
| `Operator criteria` | The verifier judges every criterion | Comma-separated criterion numbers the operator checks. The verifier records `OPERATOR` for them. See [verification.md](verification.md#verdict-values). |
| `Recovery attempts`, `Recovery attempt` | The template writes 10 and 1. On an older card without the lines, the fix-round ceiling, the mechanical retry and reassessment all assume 10 and 1 at their next evaluation. The ceiling of 10 comes from one default in `scripts/lib/reassessment.py`. | Total worker attempts allowed, and the current one. |
| `Fix rounds` | The attempts left | Round ceiling for the fix loop, 0 to 100. |
| `Loop allowance` | Three times the leading figure in `Spend basis` | Spend bound for the fix loop. |
| `Spend basis` | None; required for a fix loop | Budget line that begins with a token figure such as `4M`, then the reasoning. |
| `Fixes`, `Supersedes` | None | The stage id this card repairs or replaces. Feeds the fact ledger. |
| `Proposal` | None | The `P-YYYYMMDD-xxxx` id from `memory/proposals.jsonl` when the card lands an approved harness proposal. |
| `Capabilities` | None | Exact comma-separated tags for live lesson matching. |
| `Preparation` | Treated as `standard` | `small`, `standard` or `full`: the preparation route the card took. Lint refuses `small` on a card that claims the tick, queue admission, budget, contract gate, credential, publishing, hook or schema files, and gives a `small` card no `neighbour-checks` note. |
| `Requires GUI` | Sandboxed | `true` when a role must reach the window server. Grants that agent full machine access. |
| `Requires host access` | Sandboxed | `verifier` grants full host access to the single Codex CLI verifier of this stage, subject to the operator's sandbox settings. Use when the acceptance command needs the process table. |
| `Host access reason` | None | A nonblank reason in Metadata, required when declaring `Requires host access`. |
| `Requires network` | Sandboxed | `true` when a role must reach the network from a shell command. Opens only the socket and keeps the filesystem sandbox. |
| `Requires agent home` | Sandboxed | `true` when a role spawns an agent session that writes under the Claude home directory. Grants write access to its `session-env` directory only. |
| `Worktree dependencies` | The usual worktree setup | `local-copy` gives worker and verifier a private copy of the subscriber's `node_modules`. |
| `Verifier panel` | `false` | `true` selects the [verifier panel](verifier-panel.md). |
| `Gate` | Ungated | `stage-completed: <stage-id>` or `queue-empty`. Not allowed on a dependency card. |
| `Depends on`, `Dispatch`, `Path claims` | See the paragraph above | The dependency graph and the scheduling choice: `serial`, `pipeline` or `stacked`. |
| `Landing action` | Ordinary landing | `queue-successor` when the card hands back for preparation or restack of a successor. |

`add-stage.sh` records two digests on the stage when it queues a card:
`queued_card_sha256`, the SHA-256 of the card file, and
`queued_assertions_digest`, the card's declared assertions digest, or null
for a card with no frozen test. Each worker dispatch compares both with the
live card. A difference does not stop the dispatch. The spawn logs one
`card changed since queue: <stage-id>: ...` line and publishes one lifecycle
notice per revision of the card, so a card edited after queueing is visible
to the chat that owns the run. A dispatch does not overwrite the queue-time
values.

### Strong seating

Only the operator changes seating. To enable it for the host, the operator
sets `seating: strong` in the controller home's `config.yaml`. To restore
the default, the operator sets `seating: standard` or removes the line.
There is no environment, repository or card override.

Lint reads the first line beginning with `seating:` in column one. The
value may be quoted and a comment may follow after white space. A missing
line or an unreadable or absent file means standard seating. Any other
value, including a blank or `Strong`, gives a `seating` finding and lint
applies the standard rules.

Under strong seating, strict lint accepts `xhigh` for the worker, verifier,
fixer or referee without an `Effort approved` line and omits the
`frontier-tier` note for Fable and Astra. `max` still needs approval.
All other checks and notes stand, including cross-family pairing and the
Sol 6.1 verifier pin. Give a reason for a frontier verifier.

Only lint uses this setting. Card-test copies just that line for lint.
Its Checks and frozen test still get empty controller homes. A card that
relies on strong seating can fail lint on another host or after a switch
back to standard. Queued cards still run as written. Model and effort
defaults, budgets, caps, reserves, allowances and quota gates stay the same.

### Step 2: Worker prompt assembly

The orchestrator assembles a worker prompt from `templates/worker-prompt.md`. The prompt names the stage card path, the worker tier, and any family-specific notes the worker needs (for example, that it should not write outside its sandbox).

The prompt is short and stable. The card carries the variable content; the prompt carries the invariant rules every worker follows on every dispatch.

### Step 3: Worker dispatch and sandbox

The worker is dispatched headless. It reads the card, reads the named inputs, writes the named deliverables, and returns a short summary. It operates inside a sandbox the orchestrator has set for it. The sandbox is the role boundary, not a convenience.

A worker cannot lift its own sandbox. This is the property the rest of the protocol relies on. A worker that could decide for itself whether acceptance has passed is a worker that can hallucinate green; a worker that cannot is a worker whose claim about its own work has to be checked from outside.

A claude dispatch also does not inherit the operator's MCP servers. Left unconfigured, `claude` loads whatever user-level or project-level servers are configured on the dispatching machine: tool definitions swell every prompt's context, a child process starts per server per dispatch, and the worker gains access no card asked for. Card 120's surfacing incident was a worker whose only child process was an unrelated Obsidian vault MCP server. Every worker and verifier dispatch through `spawn-worker.sh` / `spawn-verifier.sh` therefore passes `--strict-mcp-config --mcp-config <file>`, where `<file>` defaults to an empty server list (`{"mcpServers":{}}`) written to the repo's `state/` scratch area, or to the path a repo names under `dispatch.claude.mcp_config` in `.autometta.local.yaml` when a stage genuinely needs a server. `--strict-mcp-config` makes that file authoritative rather than additive, so the operator's own configuration never merges in underneath it.

Every dispatched Claude CLI role, including the verifier's failure-class question, sets `CLAUDE_CODE_DISABLE_ADVISOR_TOOL=1` so the model named on the card works without an advisor. It also sets `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY=1` so the tool calls in a single reply run one at a time on Claude Code 2.1.348 or later. Both values override the operator's shell and pass through `op-fetch`. The dispatch reports the two pins on stderr. Other user settings are still inherited subject to the existing dispatch rules.

### Step 4: Acceptance command

The verifier runs an acceptance command outside the worker's sandbox. The command is stated or directly implied by the card's acceptance criteria. For a docs-only stage this might be a set of structural checks (file exists, no forbidden string, round-trip fidelity); for a code stage it is the project's test command, the build command, or both.

The acceptance command runs in the verifier's environment, not the worker's. A verifier inside the worker's sandbox is a verifier that cannot see what the sandbox prevented.

A sandboxed Codex role cannot read the process table through `ps` or `pgrep`.
`Requires host access: verifier`, with a `Host access reason`, is the only way
for one stage's verifier alone to gain full host access. `Requires GUI` also
lifts the sandbox but applies to other roles too. The host access line leaves
the sandbox as the role boundary for workers, including fixers and referees.
It has no effect on a verifier panel, a failure classifier, a Claude verifier,
the Codex SDK verifier or the next stage. The Codex SDK selects its own
read-only sandbox. Pin `verifier.codex.transport: cli` in the subscriber's
manifest when this grant is required.

The single Codex verifier on any `codex exec` route uses the first applicable
setting below.

1. `Requires GUI` enabled grants `danger-full-access`.
2. A nonempty `AUTOMETTA_CODEX_SANDBOX` selects the mode.
3. A nonempty `codex.sandbox` in `.autometta.local.yaml` selects the mode.
4. An existing manifest whose sandbox setting cannot be read, including
   invalid YAML, denied read permission or missing `yq`, selects `workspace-write`.
5. `Requires host access: verifier` grants `danger-full-access`.
6. The default is `workspace-write`.

Invalid mode values fall back to `workspace-write` with a warning. The host
access value is taken untrimmed from the first line starting with its label.
Strict lint requires exactly one such line anywhere in the card, exactly as
specified, in Metadata with a nonblank reason there. Full host access lets the
verifier read and write everything accessible to the operator's account,
including the candidate tree, and reach the network.

### Step 5: Verifier handoff

The verifier returns a structured report: which criteria passed, which failed, evidence for each. The report is consumed by the orchestrator; the verifier does not act on its own findings. A failing verifier report is the orchestrator's signal to re-brief, surface to the user, or abandon the stage, depending on the failure budget.

Each FAIL entry names its `failure_class` (`environment`, `card`, `oracle` or `implementation`, in repair order), describes the wider set of cases in `defect_class`, and cites the criterion, rule or constraint in `breaks`. Give each breached constraint and each failed required check its own FAIL entry after the card's numbered criteria. Quote the constraint or name the check in `breaks`. Put findings outside the card's criteria, rules and constraints in `additional_findings`, where they do not affect the verdict. The schema keeps the classification fields optional for compatibility.

A criterion's verdict is `PASS`, `FAIL`, `NOT JUDGED` (the verifier could not judge it) or `OPERATOR` (the card's `Operator criteria` line assigns it to the operator). On intake the tick asks once for any failure class a FAIL entry lacks, and corrects a single report that says PASS while holding a `NOT JUDGED` or undeclared `OPERATOR` entry to FAIL. [verification.md](verification.md#verdict-values) has the table and the intake rules.

Cross-family verification is the default. Worker in family A, verifier in family B. Two independent training distributions reduce the chance both will hallucinate the same green.

### Pipeline pairing

The autonomous loop may overlap one adjacent tail worker behind a live head
verifier. Both cards must declare non-empty, disjoint path claims, their worker
dispatch targets must satisfy the repo's `pipeline.pair_on` rule, and budget
headroom must cover two p95 dispatches. It never widens the pipeline to three.
An independent claims-only tail whose order link is gone and whose verifier
is live may head the next pair with the next adjacent independent card.
Every new pair passes the same admission checks.

Claims under `scripts/lib` keep a head serial. A `scripts/tick.sh` head may pair
with a disjoint tail, including a docs-only or smoke-only card, but a tail
claiming `scripts/tick.sh` or `scripts/lib` remains serial. `current_stage`
stays the ordered landing head. The tail waits for the head, then passes through
the actual-diff overlap check and rebase path before verification, so strict
landing order does not change.

Landing is head first for every pair. The tail carries an order link to its
head from the moment the pair forms. While the link stands, the tail does not
land ahead of a head that is pending, in progress or awaiting integration, and
never lands with a file its head's landed diff changed, at the tick's
fast-forward, at `phat-controller.sh merge-awaiting` or at the deprecated
commit in the subscriber checkout. A head that fails releases its tail, which
then lands by a plain fast-forward. Two adjacent dependency siblings may pair
only when both opt in with `Dispatch: pipeline` and claims, share the same
prerequisite set, and the base still sits at the head's recorded dispatch tip.
Siblings that edit the same file stay serial. `docs/dependency-graph.md` holds
the full rules.

A member failure drops only the current pair to serial and never latches
pairing off for the repository. Only failures caused by pairing are counted:
a claim collision discovered from the actual diffs, or a tail that cannot
rebase onto the moved head. Their machine-readable causes are appended beside
the per-stage `pairing_failures` count. Verifier FAILs on the merits, agent
deaths and provider refusals do not increment it. One attributed failure is
allowed, a count of two refuses that stage from another pair, and a landed
re-brief clears both the count and its causes.

Accepted risks: two dispatches may share a provider window when `pair_on` is
`off`; budget headroom is checked at dispatch and tokens are accounted at reap,
so a pair can overshoot the cap by up to two p95s.

### Step 6: Orchestrator integration

The orchestrator reads the diff in full. Not the summary, not the verifier's report alone, the actual diff. The orchestrator is the only party with full context across the stage; it is the last point at which a divergence between intent and output can be caught.

If the diff is correct and acceptance has passed, the stage is done. If either is in doubt, a manually driven pass-1 stage defaults to one re-brief at the same tier, then surfaces to the user on a second failure. Under the tick the failure budget is the card's: a bounded [fix loop](tick-loop.md#fix-loop) first, then up to `Recovery attempts` diagnosed worker attempts (ten by default), as described under [Pass-2 layer](#pass-2-layer) and in [verification.md](verification.md#failure-budget-and-re-brief-policy).

### Step 7: Commit

The commit is atomic and follows the per-agent author attribution rule (the same one the operator's global dev rules state, restated here so no family has to read another family's private config): committer is always the human user; author is the canonical agent identity of the primary worker; one logical change per commit. A co-author trailer is added when a second agent contributed non-trivially. The stage card is committed alongside the deliverables so the audit trail is in git, not in chat.

A dispatch involves three roles in at least two model families, so the commit records all three. The author is the worker, the coder, which keeps `git shortlog` and `git blame` attributing the code to the model that wrote it, at model-version granularity. The orchestrator and verifier are kept as `Co-Authored-By` trailers for git-native tooling, each carrying its plain canonical identity. On top of that, all three roles are recorded as role-keyed trailers carrying the clean canonical identity, so later analysis can ask which model performs best in each role:

```
Author: GPT-5.6 Sol <gpt-5-6-sol@local>

Co-Authored-By: Claude Opus 5 <claude-opus-5@local>
Co-Authored-By: Claude Sonnet 5 <claude-sonnet-5@local>
Autometta-Orchestrator: Claude Opus 5 <claude-opus-5@local>
Autometta-Worker: GPT-5.6 Sol <gpt-5-6-sol@local>
Autometta-Verifier: Claude Sonnet 5 <claude-sonnet-5@local>
```

A `Co-Authored-By` carries an identity, never a role: an annotated
`Claude Opus 5 (orchestrator)` is a different display name from a plain
`Claude Opus 5`, so the forge lists one model as two people and `git shortlog`
splits it. The role belongs in the `Autometta-*` trailers below, which is what
they are for. The `commit-msg` attribution hook strips a trailing parenthetical
from an `@local` identity, so an older card that still emits one is corrected
rather than honoured.

The orchestrator identity is read from the stage card's `Orchestrator` metadata line (it is fixed at card-authoring time); the worker and verifier come from `state.yaml`. Query one role with `git log --format='%(trailers:key=Autometta-Worker,valueonly)'` (the `Autometta-*` trailers hold the unannotated identity, so they group cleanly), and join against `state/cost-log.jsonl` for cost and token context per role. The autonomous loop emits these automatically (`scripts/tick.sh`); a manual orchestrator commit should pass the same trailer block.

**phat-controller verb commits carry the same shape.** The `scripts/phat-controller.sh` verbs write commits of their own (a card re-brief, a merge of an already-verified run branch), and they follow the rule the same way: the author is the model asserted for the call through `AUTOMETTA_CONTROLLER_IDENTITY` (or `AGENT_WHOAMI`), and the role travels in `Autometta-Controller` plus a plain `Co-Authored-By`. Attributing them to the role itself was the earlier behaviour and it was wrong in one specific way: the author field is `git shortlog`'s grouping key, so `Phat Controller <phat-controller@local>` appeared as a contributor that is neither a person nor a model, and the model that actually did the work went unrecorded in git. The journal is unaffected either way; its `actor` field has always been the role, which is correct there. Where `agent-whoami` cannot name the model the author falls back to the role, which is no worse than the behaviour it replaced, and the `Co-Authored-By` line is dropped so a commit is not co-authored with itself. Query it with `git log --format='%(trailers:key=Autometta-Controller,valueonly)'`.

When the tick creates the landing commit and the stage has cost rows, it
appends `Autometta-Tokens: <tokens> (<attempts> attempts)` after the role
trailers. The token total includes cached input. The parentheses also show
fixer rounds and unread rows when present. With unread rows, a `+` follows
the token figure. With priced rows the tick adds
`Autometta-Cost-Est: <cost to two decimals> USD`. With unpriced rows it adds a
`+` to the cost figure and follows `USD` with `(<count> unpriced)`.

```text
Autometta-Tokens: 4200000+ (3 attempts, 1 fixer round, 1 unread)
Autometta-Cost-Est: 3.00+ USD (2 unpriced)
```

Use `git log --format='%(trailers:key=Autometta-Tokens,valueonly)'` to query
the token trailer. These trailers are exclusive to landing commits created
by the tick. The total for an already-committed candidate is recorded in the
stage attempt ledger.

**The orchestrator commits, not the worker.** The worker leaves a dirty working tree as its deliverable; the verifier evaluates that dirty tree and writes its artefact; the orchestrator reads the artefact's `overall` field and acts:

- `overall: PASS`: orchestrator stages the non-state working-tree changes and commits with `--author=<worker-identity>`, plain `Co-Authored-By` trailers for the orchestrator and verifier, and the `Autometta-Orchestrator` / `Autometta-Worker` / `Autometta-Verifier` role trailers (see the attribution note above). The commit subject is `<stage-id>: <summary>`. The tick takes the summary from the stage card's title line, or uses `worker output accepted` when the card has none. The stage moves to `completed`; the commit SHA is recorded in `state/state.yaml`.
- In a single verifier report, `overall` is FAIL exactly when at least one criteria entry is FAIL or NOT JUDGED. In an individual panellist artefact it is FAIL exactly when at least one criteria entry is FAIL. Panel synthesis uses the panel vote. On `overall: FAIL`, including a PASS corrected on intake, or if `overall` is missing or malformed, the orchestrator withholds the delivery commit. The tick pins the attempt on a `wip/<stage>-attempt-<n>` branch when it can and records `wip_branch` and `wip_commit` on the stage. A FAIL the bounded [fix loop](tick-loop.md#fix-loop) can take goes to a fixer or the referee first. Otherwise the stage moves to `verifier_failed`, `current_stage` is cleared, and the run worktree is kept for review.
- Backward-compat: if a worker on an older prompt self-committed before the verifier ran, the working tree on a PASS artefact will be clean. The tick logs a deprecated-path warning and marks the stage `completed` without erroring. New stages should rely on the orchestrator commit path so the `Co-Authored-By: <verifier>` trailer appears in `git log`.

**Committed is not integrated.** The commit lands on the stage's run branch, inside its own worktree. Whether it reaches the base branch depends on whether base moved between dispatch and PASS, and during an active session it usually has: any orchestrator commit to base produces it. Both outcomes are written to the stage's `integration` record in `state/state.yaml`.

- `integration.state: merged`. Base had not moved, the run branch was fast-forwarded into it, and the run worktree was removed. Nothing outstanding.
- `integration.state: awaiting`. Base had moved. The run branch is pushed to `origin` (the record's `pushed` field says whether that worked) and it, and its worktree, are left standing for a person to merge. `autometta status` prints an `awaiting integration` line for the stage until the merge happens, and `scripts/reap-worktrees.sh` will not remove the worktree while it stands; once the run branch is contained in base, the next sweep closes the record out and collects the worktree.

Neither path checks a branch out in the shared checkout at `repo_root`. See `docs/tick-loop.md` section (j).

This concentrates the commit decision at the one point where the verifier verdict is known. A worker that self-committed before the verifier ran would land its diff with an unknown verifier identity (the cross-family co-author trailer would be missing on every commit) and would force a `git revert` whenever the verifier later said FAIL. See [[memory/decision-orchestrator-commits-on-verifier-pass]] for the full rationale and rejected alternatives.

### Fixer after a verifier FAIL

The chat or tick holding the current repair claim in phase `fixing` can dispatch a fixer on the preserved commit. The fixer uses the worker's family, sandbox and auth route. It may edit the implementation within the card's deliverables. Git metadata, the card and its own frozen assertion block are outside its write authority. The fixer may edit an earlier card's frozen block that this card amends by name, and only the assertions the amendment lists.

Each dispatch increments the stage's cumulative `fixer_round`, which survives a requeue. The ceiling defaults to `Recovery attempts` (default 10) minus `Recovery attempt` (default 1), with a minimum of 0. An explicit `Fix rounds` from 0 to 100 can lower that ceiling. At 0 the FAIL goes straight to escalation. The card's implementation attempt stays at its previous value. The fixer records a reproduction, defect class, sweep and passing result for each repaired criterion. A `dispute` requires at least one disputed criterion with its claim and evidence. It may also carry a non-empty `criteria` list for successful repairs, with the same entry schema and limits as `fixed`. A `blocked` result carries the reason the fixer could not proceed.

The fixer checks overall scope with `git diff <dispatch base> --` and the repair-only delta with `git diff <starting commit> --`, using the supplied revisions. Both compare with the current working tree and include uncommitted tracked changes. If a frozen command uses `HEAD` and reports a scope failure that disagrees with the dispatch-base comparison, the fixer runs it as written and retains the failure. The dispute records the command and result, both comparisons and their revisions, and why they differ. The fixer leaves the oracle and `HEAD` untouched.

The same claim holder runs `fix-collect`. The collector refuses a moved `HEAD`. If the tree changed, it creates one child of the preserved commit with the fixer as author. An accepted tree repair commits the Recovery log on the primary card. Reassessment accepts that repair decision once, for the stage's latest round and on the fixer's own commit. A landed fixer commit retains the fixer's authorship. Evidence cannot rescue a refused tree change.

With the tree unchanged, a fixer can supply missing records in the worker envelope's `notes` or in a new or changed non-empty regular file under `state/uat/<stage>/`. Keep every other worker field unchanged and leave `notes` a non-empty string. Use `evidence/` or the path the card names. The [fix loop](tick-loop.md#fix-loop) excludes harness records, symlinks below the stage directory and ignored worktree output. The collector compares content with the dispatch snapshot. Deleting or emptying a file does not count.

An accepted evidence round offers the preserved commit to a fresh verifier without a new commit or Recovery log. Like a tree repair, it clears the first refusal towards `repeated-refusals`. Two consecutive refusals close the loop without a referee. The stage stays at `verifier_failed` until the claim holder arms reassessment. Chat `fix-collect` prints the `reassess` command on acceptance. The tick uses the same operations under the loop bounds. Collection reports a fixer that exits without a valid envelope as failed whatever the run worktree holds.

To preserve historical evidence, a `dispute` receipt may include `notes`, `validation`, or both. Each field, when present, contains 1 to 20 entries. Each note is a string of 1 to 4000 characters. Each validation record has exactly two fields, `command` and `observed`, each a string of 1 to 4000 characters. These fields are permitted only on disputes.

The collector routes a valid receipt by its declared status and leaves the original receipt intact. For `dispute`, it holds any candidate under the round's held ref and reports the dispute claim and evidence. Supporting `criteria`, `notes` and `validation` remain in the receipt for diagnosis. An accepted `fixed` receipt produces either a `repair` or an `evidence` decision to arm reassessment.

## Contract tests: freezing acceptance as executable assertions

A prose acceptance criterion describes intent; a contract test executes it. Where a stage's acceptance can be expressed as code (most code stages, and docs stages with structural checks), the card carries a contract test whose assertions are frozen at card-authoring time. The test is the committed spec: it lands green in the same commit as the deliverable, and it cannot quietly drift from what the card asked for.

This closes the gap a requirements document leaves open. A prose doc and the code diverge over time and nothing catches it; a frozen assertion fails the moment they diverge. The contract test is the executable form of the acceptance criteria, not a second source of truth alongside them.

### Separation of powers

Three roles touch the contract test, and no role both writes the assertions and satisfies them:

- **Orchestrator authors and records the assertions (step 1).** Freeze one case per criterion and testable constraint. Record the first failing assertion on the base and its cause under `Oracle proof`, and record the digest. `scripts/add-stage.sh` refuses a card that names a test file without a `sha256:` assertions digest. A larger test, reference implementation, code map or conventions survey needs a named risk on the card first.
- **Worker satisfies the assertions (step 3), without editing them.** The worker may add fixtures, imports and scaffolding around its own card's frozen block. The assertion lines between those markers are read-only. The only frozen block the worker may edit is an earlier card's block that this card amends by name. A worker that believes an assertion on the current card is wrong surfaces a blocker (worker prompt step 6).
- **Verifier runs the assertions and guards the freeze (steps 4-5).** The acceptance command is the contract test. The verifier also checks that the frozen block was not weakened: it recomputes the block digest and compares it to the digest the card declares. A changed assertion whose new digest is not recorded in the card is an automatic FAIL, independent of whether the other criteria pass. Under the tick the verifier never sees that case: the required contract check refuses the candidate before the verifier starts, and the tick records the FAIL verdict with the checker's output (see The gate).

This three-way split is stronger than worker-writes-and-verifier-checks, because the party that authors the spec (orchestrator), the party that satisfies it (worker), and the party that polices it (verifier) are three different sessions, in at least two different model families.

### The frozen block

The assertions live between two markers in the test file. The BEGIN marker names the card it belongs to:

```
# AUTOMETTA-CONTRACT-BEGIN card=stage-cards/NN-foo.md
assert double(2) == 4
# AUTOMETTA-CONTRACT-END
```

The card records the path of the test and the digest of that block, under a dedicated heading:

```
## Contract test
- Test file: `tests/test_foo.py`
- Assertions digest: `sha256:...`
```

The digest is a fingerprint of the exact assertion lines between the markers. Because the card carries the fingerprint, the test and the card cannot move independently: changing an assertion changes the digest, and a changed digest must be re-recorded in the card or the gate rejects the commit. This is what turns "consciously change the card and the test together" from an honoured convention into a mechanical property.

### The gate

`scripts/check-contract-test-gate.sh` enforces the freeze. Its verdict is independent of file size. Its standalone verbs are:

| Invocation | What it checks | Empty change set |
|---|---|---|
| `print <test-file>` | Prints the frozen block's `sha256:` digest | Not applicable |
| No arguments, or `--staged` | Changed candidates in the index against HEAD | Exit 2 |
| `--worktree` | Changed candidates in the working tree and index, plus untracked candidates | Exit 2 |
| `--verify-card <card>` | The supplied card's named oracle, then the worktree change gate | Exit 0 if the named check succeeds |

`print` and the gates refuse a frozen block with no `AUTOMETTA-CONTRACT-END` marker after its BEGIN marker.

Changed candidates are test paths named by stage cards and `scripts/*-smoke.sh` files. Other changed paths are skipped regardless of marker text. The combined command also checks the named oracle when it is unchanged or committed: the test must exist in the subscriber worktree, carry one complete block owned by the supplied card, and have a printed digest equal to the card's valid declaration. Explicit `None` cards remain valid, as do legacy prose cards without a Contract test section. For these no-oracle cards only, the change gate is not applicable outside a Git worktree or before HEAD exists. Malformed declarations, missing tests, wrong owners, digest mismatches and invalid unrelated changed candidates fail. Only the standalone worktree gate's exit 2 for an empty change set is accepted by the combined command; real checker errors fail.

- **At verification (primary).** Use the checker shipped beside the effective verifier scripts, rather than assuming a subscriber has a current repo-local checker. Execute in the subscriber's run worktree with the actual stage card, quoting both paths:

  ```sh
  cd '/path/to/subscriber worktree' && '/path/to/autometta/scripts/check-contract-test-gate.sh' --verify-card '/path/to/stage-cards/NN-foo.md'
  ```

  The card may live in the subscriber's main checkout; the named test is always read from the run worktree. When the stage records a dispatch base, the tick includes `--base <dispatch_base_tip>` in the command, including on reassessment. This checks committed and uncommitted changes against the same base. Single and panel CLI prompts preserve subscriber prose and append this command with an executed receipt that explicitly supersedes stale repo-relative instructions. CLI verifiers repeat the command independently. All SDK transports use the shared per-stage context builder, which supplies the command, exit code and observed digest evidence to verifiers without a shell. These paths and results stay outside the cacheable rubric. A failed required check stops dispatch or SDK context construction before a PASS can be accepted. Outside reassessment, a check that refuses the candidate tree three times and passes a detached copy of the stage's recorded `dispatch_base_tip` fails the attempt rather than the repo: the spawn exits 65, and the tick writes a FAIL verdict naming the check, with its command, exit status, the checked test path and its output as evidence, and takes the ordinary FAIL path (work preserved on its `wip/` ref, `verifier_failed`, no halt). A check that cannot run, a checker line on stderr that is not its own, a base tree that fails it as well, a refusal at a stage with no recorded base tip and a refusal at a reassessed stage remain a dispatch configuration fault (`docs/tick-loop.md`). Record the command, exit code, test path, declared and actual digests, and routed result in the verifier artefact; missing evidence prevents PASS.

  Before each verifier start, the tick also runs the subscriber's leak guard
  when the operator's `pre-commit` hook is executable and the subscriber has
  a `.publish-guard.local` or `.publish-guard-strict.local` pattern file.
  It stages the candidate against the recorded dispatch base in a temporary
  detached checkout, including committed and uncommitted changes and new
  files outside `state/`. It uses the subscriber's pattern files and the
  dispatch base's chained guard scripts, including the worker's edited
  scripts in the scan. It removes the temporary checkouts after the check.
  An unconfigured guard or a clean candidate lets the verifier start.
  On refusal, it judges the base versions of the candidate's changed paths,
  including the whole base tree for the strict scanner. If both trees
  fail, the tick offers the hook just the added lines, staging each
  changed path afresh except deletions and `state/`. It counts repeated
  lines, ignores moves within a file and checks an edited line in full.
  New files and text replacing binary content are checked in full.
  A version is binary if the strict scanner skips the whole file. The
  scanner still skips added lines from a binary candidate and reads every
  added line from text, even when it contains a NUL byte. Non-regular
  entries keep their candidate form. For each rename detected by
  `git diff -M`, the tick asks the hook about the retained lines one scan
  at a time. A scan that accepts them at the old path and refuses them at
  the new path has found a new finding. A refusal at the old path without
  pattern files counts as acceptance by each scan. The base strict scanner
  runs separately from the content it checks. The whole-tree
  `scripts/check-secrets.sh` check does not run on added lines.

  A refusal on added lines fails the attempt. Otherwise the tick retries
  the whole candidate without pattern files. If it passes, the tick logs
  the inherited refusal, issues a `leak_guard_masked` notice and lets the
  verifier start. If it fails, the tick retries the base without pattern
  files. A pass there fails the attempt. A second refusal holds the repo
  with `leak guard: cannot attribute the refusal to a pattern`.

  When the original base passes or the comparison finds a candidate
  refusal, the tick writes one implementation FAIL
  criterion numbered after the card's last criterion, preserves the
  candidate and opens the ordinary fix loop. For a reassessed candidate
  the open fix loop closes as `fix-refused`. Neither refusal spends a
  verifier attempt. If the guard cannot judge any required tree, for example
  because a pattern file is unreadable, an expression is invalid, the
  dispatch base is unresolved, the checkout cannot be built or the hook
  exits unexpectedly, the tick holds the repo as
  `dispatch-configuration-fault` with the cause in `halt_reason`.
  It writes no verdict and spends no verifier attempt. The stage is
  stalled with `dispatch_configuration_fault:verifier`, or retains its
  status in an open fix loop. Hook output is kept only in
  `state/logs/<stage-id>-leak-guard.log`; the FAIL evidence points to that
  log without quoting its contents.

- **Controller card commits.** The controller uses the same added-lines
  comparison for a referee ruling, approval, parked proposal, re-brief or
  fixer note. It prepares just the card against the current branch tip.
  With an executable operator `pre-commit` hook and either local pattern
  file, the hook must accept the added lines. An existing finding alone
  does not block the commit. A new finding or a guard that cannot judge
  refuses it. On acceptance Git commits in a clean temporary worktree
  attached to the primary checkout's branch, without copying the local
  pattern files. Without an executable hook or with neither pattern file,
  Git commits in the primary checkout. The operator's hooks and branch
  protections apply in both cases. The corrected test still commits in
  the run worktree and the operator's `accept` merge is separate.

  A ruling requires the base branch and a clean card before writing.
  `rebrief` and `propose-amendment` append on the checked-out branch and
  include earlier edits to the card. A branch move, a Git error or a
  hook refusal stops the commit. The controller preserves the branch
  move and existing work, including the index. Only those two manual
  verbs leave refused text on disk for review. A later failure applying
  a ruling undoes its commit. On success the branch, index and card agree.
  The controller removes the temporary worktree in either case.

  Only `state/logs/<stage-id>-leak-guard.log` receives hook output.
  The refusal names the cause and this log on one line, without quoting
  matches or patterns. A refused ruling carries it as `reason` and the
  loop closes with its original reason. A refused fixer note carries it
  as the round's `reason` and the loop can continue. The closed loop
  records a refused ruling or the refused round it closes on in
  `fix_loop.refusal`, whatever the cause. The same line reaches the
  closing log entry, `fix_loop_closed` event and escalation. A loop
  that passes carries no refusal.

- **At commit (backstop).** The orchestrator can chain the staged gate into pre-commit alongside the publish-guard scan. Because the orchestrator is the only party that commits (step 7), this covers every stage that lands.

Scaffolding changes that preserve the frozen block keep its digest unchanged and pass. The freeze check does not execute assertions: run the card's acceptance commands separately.

To regenerate the digest after a deliberate assertion change, run `scripts/check-contract-test-gate.sh print <test-file>` and paste the result into the card's `Assertions digest` line, in the same commit as the assertion change. The gate then sees a matching digest and a card that moved with the test, and passes.

The gate distinguishes three states for a staged file, not two. A file no card names as its contract test is genuinely not the gate's business and is skipped. A file a card names as its contract test but that carries no `AUTOMETTA-CONTRACT-BEGIN`/`AUTOMETTA-CONTRACT-END` block is a violation, not a skip: absent and broken are different, and a gate that treats "nothing to check" as "nothing wrong" fails open, which is worse than no gate at all, because a passing gate is read as evidence. A marked file is recomputed and compared to its card's declared digest as described above. Consequently, a card whose `Assertions digest` line is prose rather than a real `sha256:` digest does not satisfy the contract-test requirement, and a card naming a test that carries no marker block will not dispatch clean: the worker prompt calls for the frozen block to exist and the card to record its real digest before the stage is considered done.

A regression smoke that no stage card freezes may instead declare `AUTOMETTA-CONTRACT-NONE reason=<text>` on a comment line of its own. This opt-out is for regression suites, not a test a card relies on as its contract: the gate rejects a file that carries both markers, omits the reason, or is named by a card with a real `sha256:` assertions digest.

### Tuning after landing

A card may designate a setting for operator tuning after landing. Record the
value used for acceptance, the permitted range and units, and the behavioural
checks that must continue to pass. In the frozen test, exercise the accepted
value through an explicit fixture and check that the production setting is in
range. During initial verification, read the actual production default and record
its agreement with the acceptance value in the verdict. If the exact default
must stay fixed for future releases, assert it in the regression instead.

Once independent verification has passed and the revision has landed, the
operator may select a value in the declared range. Record the accepted revision,
digest and value, the operator's selection, and the affected regression results
with the tuning change. Exercise the new production value as well as the
original fixture. The accepted run and its verdict remain historical evidence.
For older cards with an exact frozen default, or a value outside the agreed
range, obtain an explicit amendment and retain the earlier digest and verdict.
An open or failed run still uses its original acceptance criteria.

### Card lint

`scripts/card-lint.sh` reads stage cards without changing them and checks for
unfilled placeholders, unresolved decisions, unexplained same-family pairings,
missing budgets or required headings, missing inputs, unclaimed deliverables,
absolute home-directory paths, and invalid contract-test declarations. Its
default mode warns and exits successfully; `--strict` refuses any card with a
finding. It reports every missing input, not only the first. It applies the
admission rules of `add-stage`, so an unparseable Gate, Path claims, Depends
on or Dispatch line is a lint finding before it is a queue refusal. It
refuses a Spend basis that does not begin with a token figure such as `4M`
or `1.5M`, which the fix loop could not parse. `card-lint.sh [--strict]
--json <card>` prints the findings and the card's declared checks as JSON.
Run a new card through `scripts/card-lint.sh --strict <card>` before
queueing. Obtain one independent cross-family cold read by default and record
any authorised pairing exception on the card.

### Test the card before dispatch

Under one top-level `## Checks` heading, put one unindented `- red: COMMAND`
or `- green: COMMAND` per line. Use literal shell commands from the repository
root. Keep explanations with the criteria. Green expects exit zero. Red
expects the command to run and fail for the reason given in the criterion.
An empty or absent section earns a lint NOTE.

For a check whose expected exit changes when a prerequisite lands, use
`- red/green after STAGE-ID: COMMAND` with a full stage ID from the card's
Depends on metadata. The first colour applies while the dependency is
unlanded. The second applies when the dependency is completed, is no longer
awaiting integration and its recorded landing commit is an ancestor of the
pinned replay HEAD (including HEAD itself). Card-test reads the subscriber's
`state/state.yaml` and uses the recorded rebased tip, stage commit or
integration head, in that order. A known commit off that HEAD counts as
unlanded. Missing or invalid evidence earns a dependency-specific WARN and
skips that command. Other rows are evaluated as usual. After prerequisites
land, replay on the updated base and confirm that the stage's intended red
still fails for the intended reason. Replay colours describe the baseline.
The acceptance criteria and the candidate's frozen test judge the candidate.

Commit the card and test on the intended dispatch base, then run
`autometta card-test REPO CARD`. It pins the subscriber's committed HEAD when
invoked, checks the card bytes against that commit, runs strict lint and the
named contract gate, and expects a runnable frozen test to fail on that base.
Card-test copies the subscriber's history once per run and gives each command
its own local clone with the full history and a disposable home.
The clone carries the checkout's remote names and URLs. Card-test never fetches
from those remotes, and the clone refuses a push to any of them.
Each disposable checkout gets a fresh, private `TMPDIR` at most 24 bytes long.
Declared Checks and the frozen runner each get a fresh private copy of
`node_modules` when the card declares `Worktree dependencies: local-copy`.
Declared Checks also get a private copy when the usual worktree setup would
supply the subscriber's install. Both forms use the run worktree's symlink
validation. An implicit copy that cannot be prepared safely earns a WARN on
each affected Check. An explicit copy failure or invalid declaration earns a
FAIL. A frozen test with no replay runner earns a WARN, and its red proof rests
on the card's red Checks. Checks run as trusted host shell commands. When either
seat is Codex, the command also runs under the workspace sandbox. When the
worker is Claude, that additional run uses `:danger-full-access` if dispatch
grants its Codex verifier `Requires GUI` or the host access line takes effect. Checks
for a Codex worker use `:danger-full-access` when dispatch grants `Requires GUI`
and `:workspace` otherwise. An unavailable sandbox earns a WARN.
Each check has a 600-second timeout, adjustable with `--timeout SECS`.

Card-test runs a Check once where one run settles it. With a Codex seat, a
green Check runs in the sandbox first and, if it passes there, is not run on
the host, so it has a `sandbox-check-N` row and no `check-N` row. A green
that does not pass in the sandbox runs on the host and then in the sandbox
again, so the two rows can tell a seat gap from a failure. A green with a
declared seat gap runs on the host first and then in the sandbox, so the gap
never hides a failure on the host. A red Check also runs on the host and then
in the sandbox, because a command can fail in the sandbox for the sandbox's
own reasons. A red Check that is the frozen test run again takes the
`frozen-test` row's result and says so. It still runs when the frozen test
ran without dependencies the Check would be given. With no sandbox available
every Check runs on the host.

Beside the receipt, `state/card-tests/timing/<stage-id>.json` records
`total_seconds`, `load_1m_at_start` and, for each row, its `seconds` and the
one-minute `load_1m` when it finished. The receipt's own form is unchanged.
A `checks-time` WARN says when one pass over the Checks took longer than the
300 seconds after which `run-checks` stops starting Checks in card mode.

If Playwright reports that `config.webServer` failed to start, the exit code
does not prove the expected red. A sandbox Check earns GAP if its host Check
passed. All other such reds, including the frozen test, earn WARN.

A `check-N-types` WARN reports Swift or TypeScript compiler errors about types
that already exist in a host Check that failed as expected. The frozen test
can earn the same advisory as `frozen-test-types`. Card-test reads the full
output and reports up to three new errors per row, counting any others.
If the card leaves the signature unchanged, review the test against the
dispatch base and correct its use of the existing type.

For a Codex verifier, card-test also replays commands named in the numbered
acceptance criteria, after the Checks rows and before checking input symbols.
It reads inline code spans, including wrapped spans and nested bullets, and
skips the preamble, fenced blocks, HTML comments and declared Operator criteria.
Assign operator criteria using a single Metadata line with comma-separated
positive integers without leading zeroes.
A command starts with a recognised runner (`bash`, `sh`, `zsh`, `python`,
`python3`, `node`, `npm`, `npx`, `pnpm`, `yarn`, `pytest`, `make`, `swift`,
`cargo`, `go`, `uv`, `deno`, `bun`, `ruby` or `perl`) followed by another word,
or a relative path containing `/` to an executable inside the repository, with
an additional word unless the path starts with `./`. Leading environment
assignments are allowed. Commands already named in Checks or picked from
another span are skipped after trimming and normalising wrapped spans.

Each picked command runs once in its own disposable clone under `:workspace`,
with the same dependency preparation and timeout as the sandbox Checks. When
the host access line takes effect for the single Codex CLI verifier, criterion
commands use `:danger-full-access`. The line and its reason authorise these
host runs, with a Checks row already authorising its own host run. Card-test
resolves the grant using the author's environment and the dispatch decisions
for sandbox, panel and transport. An outer sandbox can still deny access to the
process table. The receipt names the extra rows `criterion-N-command-M`, with
N the criterion number and M the command's position among the picked commands
of that criterion. Exit zero is
PASS. Placeholders (angle-bracket words, `…` or `...` without a preceding `/`)
and shell expansions of named variables other than `HOME`, `PWD`,
`TMPDIR` and `PATH` earn WARN and are skipped. Single-quoted or escaped literal
variables and command substitutions such as `$(mktemp -d)` are allowed.
An unavailable implicit dependency copy earns WARN. A declared dependency
copy failure, a command failure or a timeout earns FAIL. Criterion commands
have no declared colour and cannot earn GAP. Answer a command FAIL by adding
the command to Checks with its expected colour, including red for a command
expected to fail on the base.

A non-Codex verifier has no criterion rows. If the card requires GUI access,
the unsandboxed verifier seat earns a single `criterion-commands` WARN listing
the commands that were skipped. Requires network and Requires agent home still
use the workspace replay sandbox and any FAIL names the requested grants that
the replay does not provide, except when the host access line takes effect.
Full-access replay rows name `danger-full-access` in their reason. These three
fields use the dispatch truth values `true`, `True`, `TRUE`, `yes` and `1`
exactly, taking the untrimmed value from the first line matching each field's
label. An unavailable launcher earns the existing `sandbox` WARN and skips the
criterion rows.

Read the results in order. A FAIL gives exit 1. The receipt at
`state/card-tests/<stage-id>.json` records the card hash and base commit.
Under `outputs` it keeps the end of what each command printed, when captured.
Queue insertion warns when the receipt is missing, unreadable, stale or
contains a FAIL. A fresh receipt containing only PASS and WARN is quiet.

### One queue for heavy test runs

Preparation runs tests on the machine that is also running workers and
verifiers. Several chats proving cards at once can overload it: smokes that
pass alone go red, and a sound candidate can fail verification. So heavy test
runs from every chat on the host wait in one queue, kept in the controller
home, and go in order of arrival.

There are two kinds of slot, one of each by default. A sweep starts many tests
at once: `batch-baseline.sh` and `merged-checks.sh`. A single run starts one
test at a time: `card-test`. These three take a slot themselves, so a chat that
only calls them needs to do nothing. Wrap anything else that is heavy, such as
a hand-run `run-checks` or a repo's own browser or build suite during a
rehearsal:

```sh
autometta heavy-slot --kind sweep --label "237 rehearsal" -- npm run test:e2e
```

A run that waits says what holds the slot and how many are ahead of it. On a
busy host, one whose one-minute load is above `heavy_slot_busy_load`, a sweep
also waits while a verifier or referee is running in a subscribed repo, for up
to `heavy_slot_verifier_wait_seconds`. A run that has waited
`heavy_slot_wait_seconds` goes ahead without a slot and says so: the queue
protects the host and is never a reason for work to stop.

Three callers never queue. A dispatched worker, verifier, fixer or referee is
let straight through, as is any command it starts. A command already inside a
slot does not wait for its own slot. A seat that cannot write the controller
home, such as a Codex sandbox, runs as before, and so does one whose
controller home has no `config.yaml`, such as a test fixture.

`<controller home>/heavy-slots/history.jsonl` gains one line per run with
`waited_s` and `ran_s` apart, the one-minute load at the start and the exit
status, so time spent queueing is not mistaken for time spent testing. The
keys are in [deployment](deployment.md).

### When a contract test is not warranted

Not every stage earns one. A pure-prose stage with no structural acceptance, a throwaway spike, or an exploratory card can state its acceptance in prose alone and leave the card's Contract test section as "None". The cost is real: authoring frozen assertions up front slows card creation, so spend it on durable behaviour, not on stages you expect to discard.

## The five headless gotchas

These are the original five, the failure modes documented in the source projects (fractals-from-the-90s, agentic-rag-kimble). The list has since grown to twenty-three, each with its incident and mitigation in `docs/lessons.md`; the five below are the ones the seven steps were designed around. Each one has bitten in production at least once. The contract mitigates each at a specific step; do not assume any one of them goes away on its own.

### 1. Stdin hang

A non-interactive CLI worker that reads stdin after consuming its prompt argument will block silently until the wall-clock budget expires. The canonical example is `codex exec`: it consumes the prompt arg, then reads stdin, and if stdin is a terminal it waits forever.

**Mitigated at:** step 3 (worker dispatch). The dispatch wrapper redirects stdin from `/dev/null` for every headless CLI worker. The orchestrator checklist requires this to be confirmed before dispatch.

### 2. Card-sync race

If the worker and verifier read the card from different git worktrees, or one reads while the other writes, they may act on different versions of the contract. The verifier passes a criterion the worker never had; the worker satisfies a criterion the verifier no longer checks.

**Mitigated at:** step 1 (stage card authoring) and step 4 (acceptance). The card is committed (or at minimum flushed to disk and not modified) before the worker is dispatched. The orchestrator checklist requires serialising writes before dispatch. Both worker and verifier read the card from the same committed snapshot.

### 3. Opaque log paths

If the worker writes to a path determined by a harness-generated task ID, neither the verifier nor a watching human can reliably find the output afterwards. Logs disappear into directories with names like `/tmp/<uuid>/`; debugging becomes archaeology.

**Mitigated at:** step 2 (worker prompt) and step 3 (dispatch). The stable log path is stated in the worker prompt and the card; the dispatch wrapper writes to that path explicitly. A path like `state/logs/<stage-id>-worker.log`, which is what the loop writes, is predictable; a harness UUID is not.

### 4. Sandbox-as-role-boundary

A worker that can run the full acceptance command inside its sandbox is a worker that can decide its own pass/fail. This is the path to hallucinated green: the worker reports success because nothing in its environment told it otherwise. The sandbox is what makes the worker unable to self-verify, and the protocol depends on this property.

**Mitigated at:** step 3 (sandbox) and step 4 (acceptance). The worker sandbox is set such that the acceptance command cannot pass inside it (read-only commits, blocked network, no side-effect tools). The verifier runs the acceptance command outside the sandbox, where it can observe the side-effects the worker was prevented from faking.

### 5. Prior-gate regression

A stage that satisfies its own acceptance criteria may break the acceptance of an earlier stage. The full acceptance suite covers more than just the current stage's deliverables, and a regression in a prior gate is still a regression.

**Mitigated at:** step 4 (acceptance) and step 6 (integration). The verifier runs the full acceptance suite, not just the current stage's checks. The orchestrator's integration step explicitly looks for regressions in prior gates and treats them as failures of this stage, not as someone else's problem.

## What the contract does not cover

The dispatch contract is for one stage. Anything that spans stages is out of scope for pass 1.

- **Queueing stages.** Pass 1 dispatches one stage at a time, by hand. Pass 2 layers a cron-driven tick on top of the dispatch contract to dispatch the next stage automatically. The loop is built on the contract, not in place of it. See [Pass-2 layer](#pass-2-layer) below; the loop has shipped and `docs/tick-loop.md` describes it.
- **State persistence across stages.** Pass 1 uses git itself: one commit per stage, with the card and the deliverables in the same commit. Pass 2 uses `state/state.yaml` and verifier artefacts under `state/verifiers/`.
- **Budget enforcement beyond wall-clock.** Pass 1 budgets are wall-clock per stage, stated in the card and enforced by the orchestrator. Pass 2 uses `state/budget.json` as a hard stop. Pass 1 has no spend ceiling beyond the orchestrator's judgement.
- **Multi-worker stages.** The contract is for one worker per stage. Parallel workers are an orchestrator-level pattern (see the agent-orchestrator skill) and use the dispatch contract per worker. Coordination between parallel workers (disjoint file sets, integration order) is the orchestrator's responsibility, not the contract's.

## Pass-2 layer

The autonomous tick loop is layered on this contract:

- `autometta tick`: one cron-safe pass-2 tick.
- `autometta phat-controller <verb>`: the deterministic queue verbs an operator's chat calls, each performing exactly the operation it names; see `docs/tick-loop.md` section (k).
- `state/state.yaml`: per-repo queue state.
- `state/budget.json`: per-repo budget and halt state.
- `schemas/`: JSON schemas for the state and budget files.
- `autometta status` and `autometta attach`: read-only operator views.

### Stage statuses

A stage in `state/state.yaml` carries one of seven statuses. The enum lives in `schemas/state.yaml.json`; this is what each one means to an operator.

| Status | Terminal | Counts as a failure | Meaning |
|---|---|---|---|
| `pending` | no | n/a | Queued. The next tick with capacity dispatches the first one in order. |
| `in_progress` | no | n/a | A worker or verifier owns it. `current_stage` names it. |
| `completed` | yes | no | The verifier passed it and the orchestrator committed. |
| `failed` | yes | yes | The dispatch itself failed: no envelope, an invalid envelope, a dead agent. |
| `stalled` | yes | yes | The stage ran past its wall-clock budget plus grace, or its verifier never produced an artefact within the attempt cap. |
| `verifier_failed` | yes | yes | The verifier artefact reported `overall: FAIL`. A verdict, not a casualty. |
| `superseded` | yes | **no** | An operator decided the card should not run. |

`failed` and `stalled` are usually infrastructure casualties, which is why `tick.sh --repair` puts eligible ones back in the queue and `verifier_failed` and `superseded` are left alone: one is a verdict that needs the card re-briefing, the other is a decision that needs no further work at all. Any other status is outside bulk repair.

A `failed` or `stalled` stage whose stall marker is terminal is not a casualty, because another attempt would reach the same fault. Bulk repair skips a stage whose stored `stall_marker` is exactly `verifier_content_refusal`, `run_worktree_failed`, `dispatch_base_tip_unresolved`, `card_missing` or `verifier_changed_tree`, or begins with `dispatch_configuration_fault:`. The comparison uses the stored value as it is, without trimming or substring matching, so `card_missing_x` or a bare `dispatch_configuration_fault` is not terminal. Automatic retry applies the same rule. Repair decides this from its locked snapshot before the repair cap, the claim and worktree checks, the card lookup or any requeue. A skipped stage keeps its status, marker and counters, and repair logs one line for it naming the stage, its marker and the skip. A `failed` or `stalled` stage with any other marker, or none, goes through the existing guards: the repair claim, the repair cap, the card check and the spend caps. When requeued, it gains one repair attempt. The summary line keeps its existing counts.

#### `superseded`: a card that should not run, and that is not a failure

`superseded` says the card has been retired. Later work overtook its acceptance criteria, the thing it asked for was deliberately reverted, or the problem stopped existing. It is terminal, and the tick will not move a stage out of it:

- **Never dispatched.** Dispatch selects on `pending` alone, so a superseded stage sitting ahead of a pending one is stepped over.
- **Never reaped.** A superseded stage that is still `current_stage` is released, not stalled: `current_stage` is cleared, no stall marker is written.
- **Never counted.** `budget_record_failure` ignores it, so it cannot increment `consecutive_failures` and cannot contribute to a failure-cap halt.
- **Never alerted on.** It is absent from the alert-worthy set in `scripts/alert-statuses.sh`, which is the one definition every renderer reads.
- **Not re-queued by accident.** `scripts/requeue-stage.sh` refuses a superseded stage non-zero and names the status; `--force` is required, because re-queueing contradicts a decision someone recorded.

**The reason belongs on the card, not only in the ledger.** The status says a person decided; only the card can say why. A retirement with no recorded reason is indistinguishable next month from a failure someone hid, and the ledger row alone cannot tell those apart.

**Worked example: emergence-lab, 2026-08-23.** Four stages were sitting terminal in that subscriber's ledger and raising an alert on every refresh of every panel:

```
! 05-math-formula-rendering verifier_failed crit 6
! 14-fractal-colour-cycle-pacing verifier_failed crit 4
! 15-boids-density-motion-tuning stalled
! 16-sandpile-larger-slower failed
```

Cards 14, 15 and 16 had been overtaken by later work, and 16's own implementation was deliberately reverted ten days after it landed. None of that is failure, but `failed`, `stalled` and `verifier_failed` were the only terminal statuses available, so the ledger recorded three failures that misstate what happened and `consecutive_failures` counted them against the halt cap. Card 05 is the one to be careful with: card 40's disposition table records it as a genuine failure to leave alone, while the operator later counted it among the retired four. One of those is out of date, and which one is a question for the card, answered on the card, before its status changes.

An alert panel showing four decisions the operator has already made is the cry-wolf failure card 41 fixed for the fleet pane in another form. That is what `superseded` is for.

### Retiring a card in a running subscriber

The procedure below is what an operator runs in a subscriber repo whose loop is live. It changes one field, writes one reason, and confirms the alert has gone. Run it from the subscriber's repo root, one stage at a time.

**1. Write the reason on the card first.** Before any status changes, add a retirement note to the stage card (`stage-cards/<stage-id>.md`) and commit it:

```markdown
## Retired

- **Retired:** 2026-08-24 by <operator>
- **Reason:** superseded by <what overtook it>, which landed in <commit or card>.
- **Not a failure:** the acceptance criteria below were overtaken, not missed.
```

If the ledger and the card disagree about why a stage is terminal, as emergence-lab 05 does, settle that here. A status change made before the reason is written loses the reason.

**2. Stop anything still running for that stage.** If an agent is live, substitute its registered PID and the stage ID in this block. The last command removes the run worktree once the agent has stopped.

```sh
python3 - 'state/active-agents/<pid>.json' '<stage-id>' <<'PY' &&
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import time
from datetime import datetime


def refuse(reason):
    sys.exit(f"not stopped: {reason}")


def live_processes(timeout, *, final_poll=False):
    try:
        table = subprocess.run(
            ["ps", "-ax", "-o", "pid=", "-o", "pgid=", "-o", "stat=", "-o", "lstart="],
            env=dict(os.environ, LC_ALL="C", TZ="UTC0"),
            capture_output=True, text=True, check=True, timeout=timeout,
        )
        processes = {}
        for row in table.stdout.splitlines():
            pid, group, state, started = row.split(maxsplit=3)
            if not state.startswith("Z"):
                processes[int(pid)] = (int(group), started.strip())
        return processes
    except subprocess.TimeoutExpired as error:
        if final_poll:
            return None
        refuse(f"cannot read the process table: {error}")
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        refuse(f"cannot read the process table: {error}")


record_path, stage = sys.argv[1:]
try:
    record = json.loads(Path(record_path).read_text(encoding="utf-8"))
    pid = record["pid"]
    if type(pid) is not int or pid <= 1 or Path(record_path).stem != str(pid):
        raise ValueError("invalid pid for this record")
    card = Path(record["card_path"]).name
    registered = datetime.strptime(record["started_at"], "%Y-%m-%dT%H:%M:%SZ")
except (OSError, KeyError, TypeError, ValueError) as error:
    refuse(f"cannot read {record_path}: {error}")

if card != f"{stage}.md":
    refuse(f"record names {card}, expected {stage}.md")

processes = live_processes(5)
if pid not in processes:
    refuse(f"pid {pid} is not running")
group, started = processes[pid]
try:
    began = datetime.strptime(started, "%a %b %d %H:%M:%S %Y")
except ValueError as error:
    refuse(f"cannot read the start time from the process table: {error}")
if not 0 <= (registered - began).total_seconds() <= 300:
    refuse(f"pid {pid} did not start within 300 seconds before registration")

stop_group = group == pid
try:
    os.kill(-pid if stop_group else pid, signal.SIGTERM)
except ProcessLookupError:
    # The leader may have exited on its own while its group is still live.
    pass
except OSError as error:
    refuse(f"could not signal pid {pid}: {error}")

deadline = time.monotonic() + 30
while (remaining := deadline - time.monotonic()) > 0:
    # A deadline-limited read may time out while the last snapshot still showed a survivor.
    processes = live_processes(min(5, remaining), final_poll=remaining <= 5)
    if processes is None:
        break
    still_running = (
        any(group == pid for group, _ in processes.values())
        if stop_group else pid in processes
    )
    if not still_running:
        sys.exit(0)
    time.sleep(max(0, min(0.2, deadline - time.monotonic())))
refuse(f"{'process group' if stop_group else 'pid'} {pid} is still running")
PY
scripts/requeue-stage.sh --worktree-only . '<stage-id>'
```

If the command reports `not stopped`, the worktree stays in place. Find out why, end any surviving agent process yourself by its exact PID, and use `ps` to confirm that no process of the agent remains. Only then run `scripts/requeue-stage.sh --worktree-only . '<stage-id>'` on its own. Run the same removal command on its own if no agent was live.

**3. Set the status.** One field, via the same yq to jq round-trip the tick uses, so the rest of the file is untouched:

```sh
tmp="$(mktemp)"
yq -o=json '.' state/state.yaml | jq --arg id "<stage-id>" '
  .current_stage = (if .current_stage == $id then null else .current_stage end)
  | (.stages[] | select(.id == $id)).status = "superseded"' | yq -P '.' > "$tmp"
mv "$tmp" state/state.yaml
```

**4. Clear the failure it recorded, if it recorded one.** The commands below reset the consecutive failure count and leave any halt in place. Clearing a halt is a separate decision. Use `autometta tick --reset-halt <repo-path>` for one subscriber. An exhausted token cap keeps the halt latched.

```sh
jq '.consecutive_failures = 0' state/budget.json > state/budget.json.tmp
mv state/budget.json.tmp state/budget.json
```

**5. Confirm the alert has gone.** The dashboard data is a cache, so refresh it before reading any pane, or the alert appears to persist for another refresh interval:

```sh
scripts/aggregate-dashboard.sh
AUTOMETTA_FLEET_ONCE=true scripts/attach.sh --fleet-ticker | sed -n '/^ESCALATIONS/,$p'
scripts/agent-ticker.sh . --once | sed -n '/^ALERTS/,/^$/p'
```

The retired stage should appear in neither. Every other alert should still be there: a pane that went quiet altogether means the filter is wrong, not that the fleet is healthy. `scripts/superseded-status-smoke.sh` asserts both directions offline.

Repeat per stage. Four retirements are four runs of this procedure, four reasons written, and one confirmation at the end.

### Canonical `halt_reason` values

When `state/budget.json` is marked `halted: true`, the `halt_reason`
field carries one of the following canonical strings. The set is
closed: every call to `budget_halt` in the loop writes one of these,
and nothing else overwrites a pre-existing reason on subsequent ticks:

- `token-cap`: `tokens_spent` reaches the resolved token cap.
- `tick-cap`: `clock_ticks_used >= clock_tick_cap`. Work ticks only: a
  tick that found nothing to do charges `idle_ticks_used` instead.
- `idle-tick-cap`: `idle_ticks_used >= idle_tick_cap`. Only reachable
  where an operator has set `idle_tick_cap`; it is absent by default.
- `failure-cap`: `consecutive_failures >= consecutive_failure_cap`.
- `yq-missing`: two consecutive tick fires found no `yq` binary on PATH
  to read `state/state.yaml`. The first misses a tick and the next fire
  clears the miss if `yq` is present.
- `invalid-stage-id`: `current_stage` (or a referenced stage id) failed
  the id-format validator.
- `controller-escalation` - `phat-controller.sh escalate --blocking` (or a
  verb that hit the mandate's repeat cap) raised a blocking escalation. It
  requires operator review.
  `warden-escalation` is the same reason under its card-54 name and may
  appear in a ledger written before card 58.
- `state-corrupt`: the top-of-tick integrity guard found `state.yaml`
  degenerate and could not restore it from `state.yaml.bak` (gotcha 10).
- `dispatch-configuration-fault`: a spawn failed before the agent ran for a
  reason no retry can fix (a missing credential, an unknown flag); the stage
  is marked `stalled` with `stall_marker: dispatch_configuration_fault:<role>`,
  and `halt_reason` carries a fixed label after the category when the instant
  fault check matches the worker or verifier log.

`dirty-working-tree` is retired as of the worktree-per-run backport (see
below): dispatch happens in an ephemeral sibling worktree, never
`repo_root`, so `commit_state_branch` no longer guards on a clean tree
before committing state files. Any budget file with this reason recorded
from before the backport is historical only; `budget_ensure_window`
clears it at the start of the next run window regardless of reason (see
"Budget window auto-reset" below), so it is not sticky.

`halt_reason` names the first cap reached and is kept for compatibility.
`halt_reasons` (`schemas/budget.json`) is the array beside it that lists
every cap that was over at the same check, so a tick breach is not hidden
behind a token breach. For a halt that is not a cap, it holds the bare
category alone, for example `dispatch-configuration-fault` when `halt_reason`
also carries a fault label. Both fields are cleared together.

`budget_check_caps` distinguishes "real cap hit this tick" (return code
1; one of the first four strings is selected via the
`BUDGET_CHECK_LAST_HIT` side channel) from "already halted on a previous
tick" (return code 2; caller must preserve the recorded reason rather
than overwrite it).

**`budget_ensure_window` is the only thing in the tick that clears a
halt during ordinary processing.** The automatic check leaves a halt whose
cause has gone away latched until the window rolls. An operator can clear a
halt for one subscriber with `autometta tick --reset-halt <repo-path>`. An
exhausted token cap keeps the halt latched. With no path, `autometta tick --reset-halt`
covers every enabled subscriber. Only the form with no path accepts `--reset-tokens`.
A requeue with `scripts/requeue-stage.sh` clears the halt unless `--keep-budget`
is passed. If asked to clear the halt while a spend cap is exhausted, the script
resets the stage to pending and exits 3 with the halt still latched.
Do not edit `state/budget.json` by hand.

The rc-2 log line is rate-limited rather than emitted every tick.
`budget_should_log_halt` (`scripts/budget.sh`) allows one line per
`halt_reason` per `AUTOMETTA_HALT_LOG_INTERVAL` seconds (default
3600), always logs immediately on a change of reason, and stamps
`halt_logged_at` / `halt_logged_reason` in the budget file. It decides
what is written to the log and nothing else; it never clears a halt.

### Worktree-per-run dispatch

Backported from the emergence-viewer stage-44 pilot (`memory/adopters/
emergence-viewer/feedback-worktree-dispatch-thinned-preflight.md`). Each
stage dispatches into an ephemeral sibling worktree (`../<repo>-run-<stage-id>`,
branch `autometta/<stage-id>`) cut from a base branch resolved by
`resolve_base_branch` in `tick.sh` (the subscriber/manifest `base_branch`
field if set, else the repo's current branch at dispatch time). The stage's
`base_branch` is persisted to `state/state.yaml` at dispatch so a later PASS
can detect whether the base moved in the meantime.

`repo_root`'s `state/` directory stays the single source of truth for
`state.yaml`, `budget.json`, logs, dispatch envelopes, and verifier
artefacts: the worktree gets a symlink (`state -> ../<repo>/state`) rather
than its own copy, so a worker or verifier writing to a `state/...`-relative
path (as the worker/verifier prompt templates already instruct) lands in
the shared location without any template change.

On PASS, `tick.sh` commits the worker's non-state changes on the run branch
inside the worktree, then fast-forwards the base branch to it if the base
hasn't moved; if the base has moved, it pushes the run branch to `origin`
instead and records `integration.state: awaiting` (with the branch, tip and
whether the push landed) on the stage in `state/state.yaml`, leaving branch
and worktree standing for manual integration; `autometta status` lists them. On verifier FAIL, `tick.sh` automatically
commits the non-state diff on the run branch with the worker as author, pins
the commit at `wip/<stage>-attempt-<n>`, and records that ref and SHA as
`wip_branch` and `wip_commit` in the stage record. A clean worktree whose
run branch carries commits ahead of the dispatch base, none of them yet on
a `wip/` ref of the stage, has its run tip pinned the same way, so requeue
cannot delete the only ref that holds them. A clean worktree with nothing
ahead of the base has nothing to preserve. The tick offers a preservation
commit to the operator's hooks. If a hook refuses, the tick logs the refusal,
commits the candidate without hooks and pins it on the same per-attempt
`wip/` ref. The commit remains on the run branch with the worker's
authorship and the run tip at the time of preservation as its parent.
Landing and fixer-round commits still obey the hooks. Both output streams
of commits offered to the hooks append to
`state/logs/<stage-id>-leak-guard.log`. A Git failure is loud but
non-fatal: the tick leaves the worktree standing and completes the FAIL
transition.

A preserve stays inside its run worktree. To preserve ignored output, open a
numbered item in Deliverables with its backticked path containing a slash,
outside any code fence. Use one path per item. The tick force-adds that file
or the contents of that ignored directory, such as `build/`, within the size
limit. Naming an ordinary directory such as `scripts/` leaves its ignored
`__pycache__` files out. An ignored path only mentioned elsewhere in the
section is left in the worktree, logged once with the stage id and lost at
requeue. Files already tracked or staged by the worker are committed as
usual. The tick resolves each named path to a physical path and logs any it
skips outside the worktree. A card quoting an absolute path or a bare slash
in that section no longer sends the preserve walking the disk
(`docs/lessons.md` gotcha 21).

Before re-dispatch, amend the card with the prior FAIL evidence and cite the
stage record's `wip_commit` in the re-brief. `scripts/requeue-stage.sh` removes
the ephemeral worktree and `autometta/<stage>` branch, prints the preserved
SHA, and leaves every `wip/` ref standing. Those refs are per-attempt and are
not garbage-collected automatically.

The operator's orchestration chat performs this re-brief-and-requeue step
(`scripts/phat-controller.sh`, `docs/tick-loop.md` section (k); the tick itself
retries a dead worker once). It reads the verifier artefact and the
`wip_commit` diff and follows the recorded recovery policy: ten total worker
attempts by default, with diagnosis and repair before each requeue. It acts
automatically within the agreed outcome, preserves failed artefacts and records
actual dispatches in the card's Recovery log; resettable tick counters are not
the total. `requeue-stage.sh --keep-budget` preserves all runtime gates. An
orchestrator may correct a demonstrated harness bug with unchanged criteria,
thresholds, coverage and independent evidence, recording old/new digests and
production-shaped positive/negative proof. Changed requirements, relaxed
acceptance, extra spend or an eleventh attempt need explicit operator authority.
A stricter existing operator limit wins.

Before the chat is involved, the tick runs a bounded fix loop
(`docs/tick-loop.md`, Fix loop). When every failed criterion is an
implementation defect, a fixer repairs the candidate or its evidence and a fresh
verifier judges it inside a `Loop allowance` of spend. The `Fix rounds` ceiling
defaults to the attempts left after counting the current worker attempt.
Cases the loop cannot settle go to a referee, whose
`Amendment authority` defaults to `decide-and-flag`. The chat works what the
loop leaves behind.

The same applies where there is no verifier artefact at all: a stage that went
`stalled` because its worker exited without a dispatch envelope still has its
work preserved (`phat-controller.sh preserve`), its stall marker recorded, and
a re-brief citing the preserved commit before it is requeued.

The verbs are bounded by a short negative list rather than an action
enumeration, because the recoverable actions do not need enumerating and the
unrecoverable ones are few. The governing distinction is that they may change
**what is recorded and where**, never **what was asked for or whether it was
met**. Forbidden without exception: editing a card's acceptance criteria,
objective or specification; verifying one's own dispatches; rewriting history,
pushing non-fast-forward, or moving a publish branch outward; lifting one's own
spend caps. A landing conflict is the one qualified item: a chat may resolve
one only where the run's start prompt allows it, the resolved tree is a new
candidate that needs a fresh verifier PASS before it lands, and the tick never
resolves a conflict, nor does a worker or a verifier. The dispatched referee's
authority over a frozen test is the bounded authority of `Amendment authority`,
not the chat's. The list is owned by
`docs/proposals/orchestrator-role-review.md`. The operator may step outside it
only in the conversation and by explicitly authorising it.

Two of these are enforced mechanically. Re-briefs and proposed amendments
go through an append-only guard that restores the card and refuses if the
write would have changed a single existing byte, and pushing inherits
`git-push-check`'s verdict rather than adding policy: `PUSH` act, `ASK`
escalate and carry on with other work, `HOLD` stop and report.

### Budget window auto-reset

`budget_ensure_window` runs before the pause and budget checks. On the first
tick with a missing or outdated `window_started_at`, every repo starts a new
UTC calendar day with zero tokens, work ticks and idle ticks. A dispatch is
charged on the day it is reaped. A healthy repo keeps its consecutive failure
count. A halted or at-cap repo records a closing breach, clears its halt and
resets its failures in the same write. Caps, lifetime spend, breach history,
dispatch receipts and pause fields survive. Within the day the window check
leaves the budget untouched.

### Which token cap binds: host default, repo override, drain

The daily token cap is a host decision. It is written once by
`scripts/init-host.sh` into `~/.autometta/config.yaml` as
`token_cap_total`, and every subscribed repo inherits it. A repo sets its own
`token_cap_total` in `state/budget.json` only where it genuinely differs.

`budget_effective_token_cap` (in `scripts/budget.sh`) is the single place that
answers the question, and every token comparison in that file goes through it.
First hit wins:

| Order | Source | Where |
|---|---|---|
| 1 | An active drain | `~/.autometta/drain.json`, while unexpired |
| 2 | The repo's own cap | `state/budget.json` `token_cap_total`, when present |
| 3 | The host default | `token_cap_total:` in the controller `config.yaml` |
| 4 | The floor | `AUTOMETTA_TOKEN_CAP_FLOOR`, 20,000,000 by default |

Rule 4 is why the resting state is never unlimited. A repo with no cap of its
own, on a host whose config predates this, is still capped; the floor is small
enough to be noticed rather than large enough to be harmless.
`budget_cap_source` names the winning rule for the log and the dashboard, and
`AUTOMETTA_HOST_TOKEN_CAP` overrides the config file for one invocation.

The spread this replaced was accumulated history, not policy: five subscribers
carried 3,000,000 / 8,000,000 / 100,000,000 / 150,000,000 between them and
nothing recorded why any of them held its number.

### Drain mode: the deliberate overnight run

A daily cap catches a runaway. An overnight drain is the opposite intent:
spend the provider window down on purpose and stop when the *provider* stops,
around 01:00. The two used to be the same number. On 2026-08-23
emergence-lab spent 104,942,068 against its 100,000,000 cap during a
deliberate drain: the gate refused a verifier dispatch at 00:01 with a
finished worker sitting on a passing envelope, re-halted through two attempts
to clear it, and released only when the midnight window reset zeroed the
counter at 01:01. The cap was doing its job; the number did not describe the
intent.

A drain is host-level, per run, and self-expiring:

```sh
autometta drain start --cap 400000000 --hours 8 --reason "weekly window drain"
autometta drain start --lift --hours 6          # up to AUTOMETTA_DRAIN_LIFT_CAP
autometta drain start --cap 400000000 --repo /path/to/repo   # repeatable; default is all
autometta drain start --lift --hours 6 --ignore-reserve      # also suspend the window reserve
autometta drain start --cap 600000000 --replace              # revoke the drain in force
autometta drain status
autometta drain end
```

- **Explicit.** `--cap N` or `--lift` is required; a drain with no stated cap
  is not a decision. `--lift` resolves to `AUTOMETTA_DRAIN_LIFT_CAP`
  (1,000,000,000), an integer rather than a null, because every cap comparison
  is a numeric test and `tokens_spent >= null` is not a safety.
- **Visible.** `tick.sh` logs `drain active for <repo>: token cap N until
  <time>` on every tick a drain is in force. A cap that moved silently is
  indistinguishable from a cap that was never there.
- **Self-expiring.** `expires_at` is enforced on read: the first caller past it
  moves `drain.json` to `drain.expired.json` and the resting cap applies again.
  Default 8 hours, maximum 12 (`AUTOMETTA_DRAIN_MAX_SECONDS`). There is no path
  where a drain keeps binding past its own clock.
- **Non-destructive.** No repo's `budget.json` is edited, so there is nothing
  to remember to put back.
- **Not a halt clearer.** A halt already latched survives the drain with its
  original `halt_reason`. Use `autometta tick --reset-halt <repo-path>` for a
  separate operator decision to clear it.
- **One drain at a time.** A second `start` while a drain is in force joins
  it when the cap and `--ignore-reserve` setting match and the new expiry is
  no earlier: the repo scopes are merged, and the original cap and expiry are
  kept. Any other request is refused. `--replace` is the explicit way to
  revoke the drain in force and write a new one.
- **Reserve is separate.** A drain raises the token cap only. Add
  `--ignore-reserve` to suspend the `window_reserve` hold for the life of
  that drain and no longer. That flag carries one refusal of its own: when
  `window_reserve.overnight.stop_outside` is `true`, an `--ignore-reserve`
  drain whose `--hours` would still be running past the end of the next
  overnight window is refused at `start`, because a drain must not outlive
  the window that permits it. A drain without the flag is not checked against
  the window. See `docs/tick-loop.md` section (k).

`scripts/cap-resolution-smoke.sh` asserts all of the above offline, including
the expiry and the refusal from the incident.

### Token accounting

`state/budget.json` carries `tokens_spent` and an optional `token_cap_total`.
The loop adds each finished role's usage to `tokens_spent`, which is what
makes `token-cap` an enforceable halt reason. [cost-log.md](cost-log.md) is
the full account of how usage is read and itemised; this section states only
what the budget needs.

| Question | Answer |
|---|---|
| Who charges | The tick, for workers and verifiers, on the tick that reaps the role. `phat-controller.sh` charges a fixer at `fix-collect` and a referee when its ruling is collected, whether a chat or the tick's fix loop called the verb. The spawn scripts never charge: they background the process and exit. |
| When | Once per dispatch, after exit. A worker is charged when its recorded `worker_pid` is found dead, and the pid is then cleared. A verifier is charged when its artefact is consumed. A verifier that died without an artefact is charged before it is dispatched again. |
| From what | `budget_account_tokens_from_dispatch` (`scripts/budget.sh`) reads the harness's own session transcript for the family that ran, in the role's working directory and since its start time. Only when no transcript can be read does it fall back to the log parser, `budget_parse_tokens_from_log`, which takes the last Codex `tokens used` figure or Claude `Total tokens:` line in the captured log. A panel is the exception: the tick reads the sum in the synthesis log ([verifier-panel.md](verifier-panel.md#cost)). |
| What counts | Input including cached input, plus output. |
| Replay safety | An interrupted role (a quota-refused worker, an aborted verifier) is charged under a `dispatch_id` and saved in `dispatch_charges` in the same budget write, so a replay cannot charge it twice. Receipts survive window resets. |
| Unknown usage | Non-fatal. Nothing is added to `tokens_spent`, the cost row records `usage_status: unknown`, and the phase is undercounted; `tick-cap` remains the backstop. |
| Enforcement | No separate gate. The next `budget_check_caps` or `budget_gate_dispatch` after the charge halts on `token-cap` once `tokens_spent >= budget_effective_token_cap`. |

The same reap writes one line per role to `state/cost-log.jsonl`. That log
itemises the spend; it never replaces the budget ledger.

## Which autometta runs: root resolution

There are two autometta trees on a working machine: the Homebrew install under
`Cellar/autometta/<sha>/libexec`, and the git checkout it was packaged from.
Every invocation picks one. Until card 42 each entry point picked for itself,
and on 2026-08-23 that produced two wrong answers in a single day: a committed
fix was live for the fleet tick while the installed build still held the old
file, and `autometta --version` reported whichever root the caller happened to
land on, so it could not be used to settle the question either.

### The rule

One rule, in `scripts/resolve-root.sh`, and nowhere else. Two functions, for
two different questions.

`autometta_resolve_root` answers "whose `scripts/` will this dispatch run?".
First hit wins:

| Precedence | Source | Typical setter |
|---|---|---|
| 1 | `AUTOMETTA_ROOT` in the environment | an operator, or the fleet LaunchAgent |
| 2 | `autometta_root:` in `$AUTOMETTA_HOME/config.yaml` | `scripts/init-host.sh`, at host bootstrap |
| 3 | the tree the running command is part of | nothing; it is the floor |

Rules 1 and 2 are honoured only when they name a directory that actually holds
a `scripts/` directory. A stale config entry pointing at a moved or deleted
checkout falls through to the floor instead of yielding a root with no code in
it. Rule 3 is always available, so resolution terminates without ever needing a
hardcoded home-directory path.

`autometta_self_root` answers a different question: "which tree am I part of?".
Packaging and host bootstrap act on themselves, so `install-homebrew-local.sh`
and `init-host.sh` use this one. An installer that honoured `AUTOMETTA_ROOT`
would package a tree it was never pointed at.

Every entry point that needs a root sources `resolve-root.sh` and calls one of
the two. None of them restates the rule inline, so there is exactly one place
to change it and exactly one place to read it.

| Uses `autometta_resolve_root` (the effective root) | Why |
|---|---|
| `bin/autometta` | dispatches every subcommand into the resolved tree's `scripts/` |
| `scripts/attach.sh` | the tmux panes run autometta scripts, and a viewer watching a different tree than the tick executes is the split itself |
| `scripts/subscribe-repo.sh` | records `autometta_root:` in the subscriber manifest, which is the tree that will run that repo's dispatches. It used to carry its own copy of the config-then-self precedence |

| Uses `autometta_self_root` (the tree it is part of) | Why |
|---|---|
| `scripts/install-homebrew-local.sh` | packages the checkout it lives in |
| `scripts/init-host.sh` | writes its own path into the controller config |
| `scripts/install-launchagent.sh` | reads its own plist template; which root the installed tick then runs is the plist's `AUTOMETTA_ROOT`, an operator decision |
| `scripts/dashboard.sh` | copies dashboard sources out of its own tree |
| `scripts/auth.sh`, `scripts/spawn-worker.sh`, `scripts/spawn-verifier.sh`, `scripts/spawn-verifier-panel.sh` | `op-refs.sh` sits beside them |
| `scripts/retro-grade.sh` | cd's into its own tree and sources that tree's `op-refs.sh` |
| `scripts/check-deps.sh` | answers whether the tree it was launched from is complete, so pointing it elsewhere would defeat the check |
| the `*-smoke.sh` harnesses | a smoke test exercises the tree it ships in |

Scripts that compute a `repo_root` for their own fixtures
(`validate-envelope.sh`, `validate-verifier-artefacts.sh`,
`sdk-cache-smoke.sh`, `idle-tick-smoke.sh`, `superseded-status-smoke.sh`) are
not resolving a dispatch root and are left alone.

Checkout detection compares physical paths on both sides. `git rev-parse
--show-toplevel` reports a physical path, so a root reached through a symlinked
parent (on macOS `/tmp` is `/private/tmp`) would otherwise compare unequal to
its own toplevel, be called "not a checkout", and have its uncommitted edits go
unreported. That is the same class of silent wrong answer as the original split.

`scripts/autometta-vendor-check.sh` keeps its own `${AUTOMETTA_ROOT:-~/repos/autometta}`
lookup on purpose. It runs inside a *subscriber* repo, where `scripts/resolve-root.sh`
does not exist, and it is locating the canonical upstream checkout rather than
resolving its own root.

### Telling the truth about it

`autometta --version` now names the root, the rule that chose it, the sha, and
whether the working tree is dirty:

```
autometta 384c394
  root:   ~/repos/autometta
  origin: controller config ~/.autometta/config.yaml
  sha:    384c394 (git checkout)
  state:  DIRTY 1 tracked file(s) modified under scripts/
            scripts/tick.sh
  warning: uncommitted edits in this root run on the next tick.
```

Dirty means tracked files under `scripts/` differing from `HEAD`, staged or
not. Untracked files are excluded: a scratch file in `scripts/` is not code a
dispatch runs, whereas an edited tracked script is. A root that is not a git
checkout reports its `VERSION` stamp and `state: installed build, immutable`.

Detection is deliberately exact about what counts as a checkout: `git -C` searches
upward, and the Homebrew prefix is itself a git repository, so a naive rev-parse
inside `libexec` reports Homebrew's HEAD and calls the installed build a clean
checkout. The root must be the top level of the working tree, not merely inside one.

### The dirty-checkout exposure

With the checkout as the resolved root, the working tree is production. Any
half-finished edit to a tracked file under `scripts/` is load-bearing for every
subscribed repo at the next tick, with no commit, no review and no verifier
between the edit and the fleet. That is the sharper half of the split, and it is
why the dirty state is on the face of `--version` rather than something an
operator has to think to check.

The fleet LaunchAgent currently sets `AUTOMETTA_ROOT` to the checkout, which is
rule 1, so this exposure is live. Moving the tick onto the installed build is an
operator decision, not a code change: it means deleting that key from
the plist `install-launchagent.sh` rendered (`com.autometta.tick.fleet`, the
one tick agent per machine, which is also the label `status.sh` looks for)
and accepting that a fix is live only after a reinstall. Nothing in the repo repoints a running fleet.

### Checking the split

`scripts/check-installed-build.sh` compares the two trees file by file and then
states, from the LaunchAgent's own environment rather than from assumption,
which root the fleet tick will run. Exit 0 when they agree, 1 on drift naming
each differing file, 2 when either side is missing. It is also
`autometta check-build`, and `scripts/health-check.sh` runs it on every doctor
pass so the split is surfaced without anyone having to remember to ask. The
doctor reports it but does not fail on it: drift is an ordinary operator state,
and clearing it replaces files a running tick is executing, so it should be
cleared when no dispatch is in flight.

## Pushing a release to the subscribers

Work happens in autometta. A subscriber holds a vendored copy of the contract,
and until card 48 there was no way to push an update to it: the copy was made
once by hand from the `autometta-setup` skill, and thereafter it could only
drift. Nothing said when a subscriber was behind either. emergence-lab's stamp
read `vendored_from: 496c7cc` while autometta's HEAD had moved on. It happened
to still match, and nothing would have reported it either way.

### The vendored set

Six files travel to every subscriber: the four templates in `templates/`, plus
`scripts/check-contract-test-gate.sh` and `scripts/autometta-vendor-check.sh`.

The list itself lives in `scripts/vendor-set.sh` and nowhere else. The push
reads it to know what to copy and the freshness check reads it to know what to
compare, so the two cannot come to different views of what is vendored. Adding
a file to the set is one edit there followed by a fleet push.

The freshness check takes the set from upstream rather than from the
subscriber's own stamp, deliberately. A stamp records the set as it stood when
that copy was made, so a file added upstream since would never be looked at,
and the check would call a repo current that was in fact missing part of the
contract. A file the stamp lists that upstream has since retired is reported as
`RETIRED` and is not drift.

### The stamp

`.autometta-vendor` at the subscriber's root is provenance, and it is committed
there alongside the files it describes:

```
# Autometta vendor stamp. Refresh with: autometta refresh-repo .
source_repo: autometta
vendored_from: 26213a5
vendored_at: 2026-08-24
file: templates/worker-prompt.md
...
```

`vendored_from` is the short sha of the autometta root the copy came from, as
that root reports it: a checkout's `HEAD`, an installed build's `VERSION`. It
is written by the refresh and by nothing else, so a stamp that names a sha is a
claim the refresh made rather than a note somebody left.

### The two commands

```sh
autometta refresh-repo <repo-path> [--dry-run] [--adopt]
autometta refresh-all-repos [--dry-run]
```

`refresh-repo` re-vendors the set into one subscriber and rewrites its stamp.
`refresh-all-repos` does the same across every enabled subscriber in the
registry, in weight order, through the same code path, so a fleet push and a
single push cannot behave differently. `--dry-run` reports exactly what would
change and writes nothing. `--adopt` vendors a repo that has never held the
contract before, which is how a first adoption is done; a fleet push never
adopts, it only refreshes what has already opted in.

Neither command commits. Changes are left unstaged in the subscriber for its
operator to review: autometta pushes files, and a commit in somebody else's
repository is not autometta's to make.

### What a refresh refuses

The refusals are the substance of the feature. Writing into other repositories
is the most destructive thing autometta does, and each of these is a way it
could destroy something quietly.

| Condition | Verdict |
|---|---|
| A template whose `<<placeholder>>` slots have been filled downstream | `FILLED`, preserved byte for byte, never overwritten |
| Uncommitted changes on a vendored path, staged, unstaged or untracked | `REFUSE`, naming the path |
| A stage `in_progress`, a live agent, or a tick holding the repo lock | `SKIP`, naming what is running |
| `repo_path` not on disk, or not a git repository | `SKIP` |
| The autometta source repository itself, including through a run worktree | `SKIP` |
| No stamp, and `--adopt` not passed | `SKIP`, saying how to adopt |
| Subscriber disabled, or a `.yaml.disabled` registry entry | `SKIP`, named in the run's summary |

A filled placeholder is the template working as designed, so it is the one
thing a push must never clobber; `scripts/vendor-set.sh` holds the single
implementation of that test, shared by the push and the check. Everything
skipped is named with its reason. A fleet command that quietly omitted the
retired entries and the repo with a worker in flight would read as "covered
everything" when it had covered two of nine.

`scripts/refresh-smoke.sh` drives every case above against a disposable
controller home and four throwaway repos under `$TMPDIR`, and writes nothing
outside it.

### The staleness warning

The tick checks vendored files against the autometta root it is running from,
accepting identical content and filled placeholders. Once per repo per pass,
it reports either file drift or a behind stamp over current files:

```
stale vendor: /path/to/repo holds the contract from 496c7cc, autometta is at 26213a5; drifted files: templates/stage-card.md; dispatch continues; run: autometta refresh-repo /path/to/repo
vendor stamp behind: /path/to/repo, 6 vendored files current; dispatch continues; run: autometta refresh-repo /path/to/repo
```

A stamp lag is cosmetic; drift is what the word stale means. Only drift
appears as a fleet warning, with the affected paths. Both log forms say that
dispatch continues. Taking a release is the operator's decision, and only
`autometta refresh-repo` restamps: the tick never writes to a subscriber's
tree. A subscriber with current files and a matching stamp, or with no stamp
at all, says nothing.

### Envelope path migration (card 104)

Card 104 (2026-09-01) renamed the worker's completion signal from "handoff
envelope" to "dispatch envelope" and moved its path from
`state/handoffs/<stage-id>.json` to `state/envelopes/<stage-id>.json`. The
name was retired because it collided with the unrelated session handoff
(`HANDOFF.md`) closely enough to cause a real misconfiguration:
`handoff.mode` was set to `envelope` in this repo on the strength of the
shared word, which silenced the session handoff outright. See
`docs/dispatch-envelope.md` for the full account.

The vendored set (above) is exactly what makes this migration reachable
only through a dual read, never a flip. `tick.sh` is central and moves the
instant this change lands in `autometta`, but the file that tells a worker
*where to write* is `templates/worker-prompt.md`, a vendored copy each
subscriber holds until an operator runs a refresh. A straight rename would
have every un-refreshed subscriber's worker keep writing to the old path
while a tick.sh that only read the new one found nothing there: every
completed stage on every stale subscriber silently scored as stalled, one
dispatch at a time, until someone happened to refresh. `worker_envelope_path()`
in `tick.sh` reads `state/envelopes/<stage-id>.json` first and falls back to
`state/handoffs/<stage-id>.json`; the new path always wins when both exist.
`scripts/envelope-migration-smoke.sh` exercises all three path combinations
(new only, old only, both) against the resolver directly, then drives a
throwaway subscriber through the real `_process_repo_locked` reactor twice,
once with a worker writing only the new path, once with a stale-subscriber
worker writing only the legacy path, proving each one lands a stage as
`completed`, not just that the resolver picks the right file.

Only the writer moved. The 142 envelope files already sitting in
`state/handoffs/` across the fleet as of 2026-09-01 were left exactly where
they were: a stage mid-flight must not have its completion signal relocated
underneath it, and the dual read makes moving them unnecessary.

The old path is a compatibility shim, not a permanent second contract, and
it stays until a checkable condition holds: every registered subscriber's
`.autometta-vendor` stamp records a `vendored_from` sha that is a descendant
of (or equal to) the commit that lands this migration, i.e.
`git merge-base --is-ancestor <this-commit> <stamp-sha>` for every enabled
entry in the subscriber registry. Nothing sweeps that automatically today.
Retiring `state/handoffs/` from `worker_envelope_path()` once it does is a
separate, later card.

## Reading order for a new operator

1. This document.
2. `templates/stage-card.md`: the template you fill in to dispatch.
3. `templates/worker-prompt.md`: the invariant rules the worker reads.
4. `templates/orchestrator-checklist.md`: run through this before every dispatch.
5. `docs/lessons.md` (stage 1): the gotchas in more detail, with incident notes from the source projects.
6. `docs/verification.md` (stage 1): the gate model, in more detail than the acceptance section here.
7. `docs/setup.md`, `docs/deployment.md`, and `docs/observability.md`: pass-2 operator flow.
8. `stage-cards/`: real stage cards used to build Autometta itself.

## Referee rulings

A chat or the tick calls `phat-controller referee REPO STAGE [TRIGGER [VERDICT]]` on a preserved failure. An open fix loop refuses the `chat` trigger. The referee runs in the other family from the fixer. It reads the failure history and writes its ruling and proof artefacts under `state/uat/<stage>/referee/<round>/`. The controller checks the dispatch snapshot and commits permitted changes. A fresh verifier judges every proposed landing against the Objective.

The dispatch record at `state/uat/<stage>/referee/<round>.dispatch.json`, its SHA-256 on the stage and the authority in the committed card make changes to the recorded inputs tamper-evident against an unsandboxed referee.

The default amendment authority is `decide-and-flag`. If either the card at
its dispatch base or the run selects `park`, an `amend` ruling that changes a
criterion's meaning is recorded as a proposal for the operator to decide.
Under `decide-and-flag`, the controller applies and flags that ruling. A
`correct` or `tighten` ruling preserves the criterion's meaning and can be
applied under either authority, including `park`.

Both test changes require four proofs. For `correct`, identify the existing
requirement, show a valid case rejected before the correction, show it accepted
after, and show an invalid case still rejected after. For `tighten`, identify
the existing requirement, show an invalid case accepted before tightening,
show it rejected after, and show a valid case still accepted after. Tightening
must keep the existing frozen lines in order.

For every applied change to the frozen test or a criterion, the controller
appends a `## Referee ruling` section to the card and creates a hand-back
entry in `state/referee-flags.jsonl`. Test changes update the card's assertions
digest and record both digests in the ruling section and commit trailer. The
flag records whether the ruling changed the criterion's meaning. Read the
hand-back with `phat-controller referee-flags REPO [--since TIME]` and send
the candidate through fresh independent verification.

The command prints one JSON result. Exit 0 means a referee started or its ruling supplied a reassessment decision or fixer brief. Exit 3 covers a live referee, refusal, or a ruling that parks. Exit 1 reports a missing ruling or an operational failure.
