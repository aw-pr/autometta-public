---
name: autometta-card-review
description: >-
  Interview the operator and review one Autometta stage card before it is
  queued. Check the judging seat, review the frozen cases, run strict lint
  and card-test, and obtain one independent cold read. Use when the operator
  says "write a card for X", "card it up", "card up", "is this card ready",
  "review the card", "grill the card", "check the queued cards", or when
  autometta-run-design hands over one card from a batch. Not for planning
  or sizing a batch (autometta-run-design), writing the frozen test
  (autometta-oracle) or minding a live queue (autometta-escalations).
---

# Card interview and readiness review

For requests to card up several changes, use `autometta-run-design` section 1
first. Use subagents for independent drafts where practical, then apply this
review to each card. If you are already a delegated author, stay within your
assigned lane worktree beside the repo, never in a session scratch or
temporary folder, and return findings to the parent without delegating again.
Commit each card and its test as soon as each is written.

In the brief for delegated evidence work, require commits with `agent-whoami`.
Never bypass a Git hook through `--no-verify`, `core.hooksPath` or any other
means, and report refused work left uncommitted. Stop only processes the
subagent started, by PID and never by pattern.

Across this repo's history, more than half of the failed attempts with a
known cause traced to the card, not the worker. In order: a criterion the
judging seat could not satisfy or that was already red on the base,
missing harness context, an undecided design question, wrong path claims,
a wrong or toothless oracle. Each was a question nobody asked before
spending a dispatch. This skill asks them.

The card's `- **Open decisions:**` metadata line is the exit condition: the
card is not queued for execution until it reads `none`. Known implementation
uncertainty or an explicitly assigned evidence task is not an undecided product
choice; record it as a risk or deliverable, not as an endless readiness blocker.

## Choose the route first

Choose by the size and risk of the change. Do not use its folder or judging
seat to decide. Take the first row that fits.

| Route | When it fits | What it needs |
| --- | --- | --- |
| In chat | The operator is present, the change is a few lines and easy to undo, and an existing test or a look by eye settles it | No card. Make the change, run the tests that cover it, and commit |
| Small card | About 30 changed lines or fewer in named files, tests aside, and no landed frozen test changes | The steps below |
| Any other card | Everything else | [Preparation by card tier](#preparation-by-card-tier) |

A small card needs one frozen test, its base red, one positive control,
strict lint and `card-test`.

- The cold read and claims closure are optional on a small card.
- Rehearse only the suites that read what the change touches.
- A change to the tick, landing, queue admission, a gate, a budget,
  credentials, publishing or the form of stored state is never small, however
  few lines it takes.

Before drafting, tell the operator the route, the expected preparation time
in minutes, and the expected worker and verifier times alongside it. Say
when working in chat would be quicker. If the operator names a route, use
it. A harness change made in chat needs their yes to that change.

When preparation reaches twice your estimate, or exceeds the expected
combined worker and verifier time on a small card, stop and ask the operator
whether to queue the card as it stands, make the change in chat, or carry on.

If the reference you built to prove the test is already the finished change,
say so and offer to land it in chat.

## Lighter preparation, on trial to 14 January 2027

The operator changed preparation on 31 December 2026, after a month in which
preparing a harness card cost three to four times what running it did. Until
14 January 2027 this section applies wherever a later section or
`autometta-oracle` asks for more.

Record the route on the card as `- **Preparation:** small`, `standard` or
`full`. Strict lint reads it and the Throughput page compares the routes.

| Route | When it fits | What it needs |
| --- | --- | --- |
| `small` | As in [Choose the route first](#choose-the-route-first) | The steps given there |
| `full` | A change to the tick, landing, queue admission, a gate, a budget, credentials, publishing or the form of stored state, and a UI card that is not small | [Preparation by card tier](#preparation-by-card-tier) |
| `standard` | Every other card, harness cards included | The `small` steps, the card's own Checks run once against a stand-in, and the tests the lint neighbour note names run once. A cold read only for a risk named on the card |

On every route:

- Draft in parallel and prove in series. `card-test`, `batch-baseline.sh`
  and `merged-checks.sh` wait in the host's queue by themselves. Wrap any
  other test run in `autometta heavy-slot`. Never start test runs from
  several authors at once.
- Work in this order: draft, base red, one build that passes, the cold read
  where the route has one, fold its findings in, then the altered stand-ins
  and `card-test`. Folding a finding in then repeats no proof.
- Run `card-test` once, when the card and its test are final. While
  drafting, run the frozen test and strict lint directly. Run it again only
  if the card or its test changes, a prerequisite it names lands, or a later
  landing touches a file the card claims or its Checks run. Another card
  landing is otherwise no reason, and the stale receipt warning from
  `add-stage` is then expected.
- Do not run the whole suite for a card or to open a batch. Cite the last
  merged sweep recorded for the base and `scripts/known-red-smokes.tsv`, and
  run one test on the base only when its colour is in doubt. Run
  `batch-baseline.sh` when no sweep is recorded for the base.
- Keep Checks to the frozen test and the tests that guard what this change
  could break. The merged sweep covers the rest. `card-test` warns when
  the Checks take more than 300 seconds.
- Prove each negative or control case with one altered stand-in. After an
  edit, rerun only the case that changed. A `full` card keeps every
  stand-in `autometta-oracle` asks for.
- A card whose deliverables are prose alone (skill, doc or template
  wording, with no script, schema or configuration) takes no frozen wording
  test and no altered stand-in. Quote the wording on the card, leave
  `Contract test` as `None` and let the verifier judge the diff.

A change that re-pins a landed frozen test is never `small`. On a `small`
card "one frozen test" means a handful of cases, not a matrix.

The operator reviews this section on 14 January 2027. Go back to the
earlier rules sooner, and tell the operator, if among the cards prepared this
way a failed attempt traces to the card or its test on more than one card in
five, or fewer than 65 in 100 pass at the first verdict. Count UI cards
apart. `autometta dashboard --open --page throughput` shows both by route.

## Preparation must earn its cost

The default is strict lint, one frozen case per criterion and testable
constraint, a recorded base red, a positive control for every frozen case and
digest, and one independent cross-family cold read. Honour an authorised pairing
exception and record it on the card.
A larger test, reference implementation, code map or conventions survey
needs a named risk on the card first.

Optimise total cost to a verified result, not a perfect first-attempt rate.
Preparation is useful when it prevents an ambiguous, impossible or unsafe
attempt; it must not become a second implementation before the worker starts.

- Record preparation usage separately from the worker/verifier estimate.
  Include authoring, test harness work, reference experiments, cold reads and
  orchestration chat sessions. Compare like units: cached-inclusive tokens with the
  same token measure, or provider cost with cost. Report cached input separately;
  a dashboard prediction and a historical token estimate are not interchangeable.
- Use a coding-tier model for routine readiness work. When the operator enables
  [strong seating](../../docs/dispatch-contract.md#strong-seating), you may
  use the stronger tier for card authoring and cold reads. Reuse exact-head evidence
  and cold-read findings; rerun only checks invalidated by code, environment or
  acceptance changes. Read narrow files and excerpts instead of full histories.
  A frontier session is for a concrete unresolved judgement, not polling.
- Before dispatch establish the outcome, scope, judging seat, executable core
  check, known baseline failures and spend/stop limits. Do not pre-implement the
  whole feature or build a comprehensive new evidence framework to avoid a
  bounded worker failure. Follow the oracle skill's proportional proof rules.
- If the operator authorises a bounded attempt with incomplete new coverage,
  record precisely what is validated, defective or deferred, who supplies the
  remaining evidence, and what prevents PASS without it. Existing frozen tests
  and criteria stay binding except demonstrated semantic-preserving harness
  corrections under the recorded recovery policy, or explicit amendments. A broken harness is
  inadequate evidence, not a proven product failure. Never count skips as PASS
  or label an implementation card prose-only to evade the gate.
- Once the card is actionable, hand it to the worker. Use the deterministic tick,
  heartbeat and shell state-change waits for monitoring; invoke a model for a
  concrete failure or decision. Do not spend model turns watching unchanged logs.

### Snapshot preparation usage

Run `prep-start` in the target repo before the chat's first authoring turn.
The meter is passive measurement that records the interval and never stops
or interrupts authoring.

Use the configured scripts root reported by `autometta --version` to find
the checkout launcher. The command on `PATH` can report the root even when
it predates `prep-start`. Run this from the target repo with `card` set.

```sh
prep_autometta() (
  prep_version=$(autometta --version) || exit 1
  prep_root=$(printf '%s\n' "$prep_version" | sed -n 's/^  root:   //p')
  if [ -z "$prep_root" ] || [ ! -x "$prep_root/bin/autometta" ]; then
    printf '%s\n' 'Configure the Autometta scripts root to a checkout with bin/autometta.' >&2
    exit 1
  fi
  AUTOMETTA_ROOT="$prep_root" "$prep_root/bin/autometta" "$@"
)
prep_autometta prep-start "$card"
```

Successful insertion of this card ends the meter. To end it explicitly, run
`prep_autometta prep-stop` from the same target repo using the function above.

Record the UTC start and explicit transcript paths against the card or run
when authoring starts. Take an `autometta prep-usage` receipt for the full
scope at admission. Use the recorded start and include all authoring and
cold-read sessions for that scope. Add one `--source` per transcript in
attribution order.

```sh
autometta prep-usage --since "$authoring_started_utc" --until "$admission_utc" \
  --source preparation codex "$author_transcript" \
  --source cold-read claude "$review_transcript"
```

Omit `--until` for a live snapshot. Keep the admission receipt with the card or
run evidence so landing and hand-back can compare against it. Compare
`total_tokens` with cache-inclusive dispatch `total_tokens` for the same card
or run and compare `cost_usd_est` in USD where prices are available. Record
incomplete usage or missing prices alongside the known subtotal. See
[Session receipts](../../docs/cost-log.md#session-receipts).

For parallel carding, stagger the start of drafting waves and read the shared
`autometta prep-usage` receipt early enough to narrow the remaining work.
Include each subagent transcript once. Report missing usage explicitly.

## Preparation by card tier

- **Harness card.** Any card in the Autometta repo, or any card whose
  deliverables include `scripts/`, `skills/`, `schemas/` or `templates/` of
  an Autometta install.
- **UI card.** A card with a criterion judged from rendered pixels, a browser
  or a native window (screenshots, Playwright, AppKit). A terminal UI is a UI
  card only when a criterion is judged from a live terminal render.
- **Ordinary card.** Everything else, including cards for terminal text output
  or unit-tested terminal UI logic.

The cold read is optional on ordinary cards. The regression
rehearsal is optional on ordinary cards. Claims closure is optional on ordinary
cards. Full preparation is required on harness and UI cards.
A [small card](#choose-the-route-first) follows the steps for that route,
including for harness or UI work.

For ordinary cards, these exceptions take precedence over
claims closure in [1. Interview, briefly](#1-interview-briefly), regression
rehearsal in [2. The oracle](#2-the-oracle) and the default cold read in
[3. Cold read by the other family](#3-cold-read-by-the-other-family).
Apply the corresponding completion checks when those steps run.

Every card still requires strict lint (`card-lint.sh --strict`), `card-test`,
base-red proof, a positive control and the oracle's negative-case cross-check.

Prepare each batch in a fresh chat. Every card carries a preparation receipt
naming the steps that ran.

## Recovery limit

Record `Recovery attempts: 10` for a normal stage: initial attempt plus at most
nine diagnosed repairs, subject to existing spend/quota gates. A stricter
operator limit overrides it. This is the orchestration-chat policy, not an
automatic retry counter in the tick. The card's Recovery log preserves actual
worker starts across requeues; missing evidence still prevents acceptance.

## 1. Interview, briefly

Look facts up yourself (grep, read the files, run the commands); put only
decisions to the operator. Ask in rounds: each round, every question whose
prerequisites are settled, numbered, each with your recommended answer
worded so that "yes" accepts it. Keep the whole interview to about five
questions; needing more usually means the card is two cards. Write each
answer into the card section it belongs to, never into chat alone.

Work through this list in order, and stop early when the card is small
enough that its diff fits one sentence:

1. **Outcome.** One observable outcome, and the command that shows it.
   Read any existing helper named in the Objective against the card's own
   Constraints before freezing, and resolve any conflict on the card.
2. **Seat per criterion.** Who judges each criterion, with what command,
   and can that seat run it? Codex roles run under workspace-write: no
   socket unless `Requires network`, no browser unless `Requires GUI`. A
   one-shot `claude -p` session cannot wait for a background batch. The
   wall clock is what the card declares. If the command depends on the
   harness or worktree, run a quick probe in the actual judging seat. Check
   that the browser launches, the seat can write to its permitted evidence
   directory, or `/bin/ps` can inspect a known process on the host, according
   to what the criterion needs. Use the existing network and provider gates
   for connectivity and route availability. Record the commit, seat, sandbox,
   worktree, command, exit status and observed result with the card evidence.
   Record an unavailable capability as an environment gap and preserve the
   cause separately from the result of any product assertion that ran.

   Before queueing a UI card with a Codex verifier, launch every browser engine
   the frozen spec uses from a dispatched Codex seat. `card-test` skips
   criterion commands for a seat with `Requires GUI`.

   For a check or regression pass that outlasts one tool call, the card must
   tell the worker to run it in foreground groups and never wait on a
   background job or use a sleep to wait for it.

   A criterion judged by observing a live terminal such as tmux with
   populated rows must name how the verifier seeds those rows. Specify a
   fixture collector, a harness path or a seeded replay script shipped with
   the card. Cat-herdr card 38 required populated tmux rows without saying
   how to seed them.

   When a card is reseated, probe the new worker's seat as well as the
   judging seat for hardware, network and package access.
   Assign any deliverable's Git index steps (`git rm --cached`, `git mv`,
   `git update-index`) to the orchestrator before queueing, since the worker
   may not change the index.

   Name the port and check what is listening for every command that starts
   or reuses a server, including Regression commands. Give a suite that
   would reuse a running server its own port and config, and run it green once.
   Trace each UI interaction named in a criterion to the oracle action or
   worker capture that performs it. If the verifier can only inspect a
   capture, name the evidence file and the role that produces it on the card.
   For a UI card, ask which browser the operator uses for review and run the
   rendered checks there as well as in Chromium.

   For wall-clock or frame-time criteria, the verifier's run decides the
   verdict and the worker records readings. Never require a pass from each
   seat. The quiet check before a timed read names the processes using the
   GPU, including any local training run.

3. **Baseline.** Draft `## Checks` with each literal command and its expected
   red or green result. Before the cold read, commit the draft card and oracle
   on the planning base and run `autometta card-test REPO CARD`. Take the
   labels from the isolated replay, which gives the host and applicable Codex
   seats a disposable controller home and sets `AUTOMETTA_HOME`. Use the
   replay to run each literal Check as written. Record the command, base SHA,
   seat, environment, exit status and observed passed, failed and skipped
   counts where the command reports them. Include any explicit environment
   settings needed to reproduce a stated count. For a seat-specific
   requirement, probe required socket operations, including localhost bind.
   Specify a bind-capable seat when transport itself is under test, or name
   the offline fixture that exercises the assertion. Record a denied bind as
   a capability gap.
   An unintended baseline failure (card 116), or
   one that forbids what a tool does by design (card 122), is a card
   defect. Record environment gaps in the baseline evidence and give each
   replay GAP a disposition before the cold read.

   When a card names `autometta run-checks`, confirm before queueing that
   `autometta run-checks --help` exits 0. An older installed launcher refuses
   the verb until the package is reinstalled.

   Before a card lists as green a Check that can fail on its own time limit,
   run it ten times in a row on the base and record any misses with the load
   from `uptime`. If any run misses, leave the Check out or have its limit
   repaired first.

   Run every other command documented on the card, including fixture,
   capture and reference setup, as written from the seat that will use it.
   `card-test` replays only the Checks and literal criterion commands.
   Test reference setup from a clean shell, and put the path resolution
   and pin check before the commands that depend on them.

   Write baseline counts, `Oracle proof`, `Cold read` and preparation lines
   only once the evidence exists, leaving them as `pending` until then.
   Check each swept, preset or manual setting against the minimum, maximum
   and clamps in the code it drives, including the renderer. Read back the
   effective value for a manual setting.
   For a promised literal command such as `node script.ts`, check that every
   import, including those from landed prerequisites, resolves under that runtime.

   Say whether preserving frozen contracts requires unchanged bytes or a
   green run, and list each regression that must be green in `## Checks`.
   For expensive validation, name the small iteration sample, the final
   matrix by runtime and seat, and the changes that invalidate a result.
   A repo holding the contract but lacking `state/state.yaml` may card its
   first batch before subscribing. `card-test` skips its `red/green after`
   rows, so rerun it after `autometta init` and before queueing.

4. **Surfaces.** Every surface the change touches (CLI and TUI, table and
   detail pane, schema and fixtures) is a deliverable with an assertion.
   When adding a mode or view to an existing UI, name the engine it reuses
   and list the behaviours that carry over (motion, precision, controls,
   charts), with an assertion for each.
5. **Claims closure.** For every symbol, field or rule the card changes,
   grep its consumers and read them. Each file the worker must touch is a
   numbered Deliverable inside Path claims. Card 113's first attempt spent
   822k tokens finding one unclaimed schema.

   If a card moves code between modules, threads or workers, list every frozen
   test that hooks, routes or patches that code, including already-red tests.
   Record whether each test's hook still captures.

   For every function whose return value changes, grep the tests for
   assertions on its exact output. Name them as permitted edits or keep
   the old output as the default.
   For each timestamp, uuid or random field added to stored rows, find tests
   that compare whole output across runs and exempt them or name the permitted edit.
   Check every field a card decision writes against its schema and list any
   missing declaration as a deliverable.
   Follow changed data into derived outputs such as a search index or graph
   projection, and claim those consumers or state what must stay unchanged there.

   A live candidate is uncommitted, so check the working tree against `HEAD`
   (`git diff --name-only HEAD`) plus `git status --short --untracked-files=all`
   and read each new file. Never tell the worker to commit.
   For a criterion naming exact paths, exclude the harness's own `state` link with
   `git diff --name-only HEAD -- . ':(exclude)state'` and
   `git status --short --untracked-files=all -- . ':(exclude)state'`.
   These commands exclude everything under `state/`, so name any deliverables there separately.
   Keep the run branch checked out and confirm the run worktree's `HEAD` is
   an ancestor of the base branch before checking scope. After a pipeline
   tail is rebased, the older dispatch base also includes the landed head's files.
   Use `git diff --name-only "$dispatch_base" HEAD` only for committed work
   being replayed. Use the merge base of
   `dev` and `HEAD` only as a fallback and only while it still identifies
   the original fork point. Strict lint flags a direct scope diff against
   the moving `dev` tip in Checks.
6. **Out of scope.** Name what the worker will plausibly touch and must not.
7. **Size.** The work fits one fresh context window and the card's
   wall-clock band; otherwise split it along a vertical slice.
8. **Prior walls.** `scripts/facts-query.sh --predicate failed-criterion`
   and the `## Re-brief` sections of related cards; carry forward any wall
   a previous card hit.
9. **Restore and re-brief steps.** If the card restores files from an
   earlier attempt (`git checkout <<sha>> -- .`), check what else that
   rewinds: the card file itself is usually in that tree.
   When a source changes format, reread the manual evidence wording on
   every dependent card and name the representation the verifier should expect.
10. **A finish line for verifier judgement.** A criterion the verifier
   judges with fixtures of its own is a closed list of named cases. Say
   in the criterion that the list is the whole of it, and that anything
   further the verifier finds goes in `additional_findings` as a proposed
   follow-up with its reproduction, failing the stage only when it breaks
   a listed case or another criterion. A universal claim ("no path lets
   X") is judged by the diff and the listed cases. A re-brief never asks
   the verifier to hunt for "other members of the class". Card 199 failed
   seven attempts and emergence-lab 170 and 171 three each because each
   verdict found a new, narrower case (P-20261130-b587).
11. **Amendment authority.** The tick's fix loop and its referee can
   change a frozen test or criterion. Ask whether this card needs
   `Amendment authority: park`. The default, `decide-and-flag`, lets the
   referee apply a proven correction and flag it for the operator, which
   suits a card with exact criteria. A card whose criteria are
   judgement-heavy, or whose oracle is thin, should park, so a human
   decides any change to what counts as done.
12. **Criterion wording.** Frame an absence rule in terms of what the
   change adds and name the files that retain existing references.
   For a rule with no frozen case exercising it, list the triggers by name,
   including display controls and kinds of failure, and say for each whether
   the rule applies, falls back or is out of scope. A keyboard rule specifies
   what happens with a modifier key held and with focus in a text or range input.

   Check that the card's defaults and fixed ranges can avoid every look it
   calls a failure. For a criterion judged from generated frames, open those
   frames from the base and a passing build before queueing. Say in the
   criterion what each named defect looks like and what is present on both
   that could be mistaken for it.

   Restate absolute non-interference rules by specifying which paths may
   do the work and that a delay or failure there leaves the protected outputs
   unchanged. Where the verifier reads prose for truth, require the worker
   to list each changed sentence stating a number or rate beside the code line
   it rests on.

   On prose or documentation cards, tell the worker to try to break every
   number, bound and universal claim before finishing by varying sizes,
   starting points and renderers. Correct any claim that fails or describe
   what is typical instead.

Once Inputs, Deliverables and Path claims are drafted, run
`autometta lessons match "$repo" "$card" --role author`. Check the local
evidence the lookup cites and apply relevant lessons to the draft before
freezing it. Use `- **Capabilities:** tag-one, tag-two` for capabilities the
card explicitly exercises. Workers and verifiers get fresh advice at dispatch.

## 2. The oracle

For a card that changes a card-text parser or governs work admission,
state the grammar in a table on the card before queueing. Specify the
section in scope, accepted fence forms and how to handle duplicate fields,
whitespace and missing fields so the verifier has a rule for each case.

For a state machine that more than one actor can move, add a grid of phase
by actor showing who may move each phase and what the other actor must reread
first.

If the card earns a contract test, run `autometta-oracle` now; the answers
above are its input.

A frozen case with no positive control, including one waiting until a
prerequisite lands, is an open decision for the operator, never a note.

For browser, timed or reference-build cases, check the card against
`Browser cases`, `Timed cases` and `Reference builds` in `autometta-oracle`.
For a calibrated band or a case that might read outside the repository,
check step 4 of its Procedure.

Run every frozen contract in the repo on the baseline and record the
full-suite result on the card at authoring time. Include every frozen
contract in the green regression gate or name each excluded contract on
the card and explain why it is red or irrelevant on the base.

Before recording any claimed exit code for a checker or gate, verify it
by running the installed checker or gate on the base.

### Regression rehearsal

See [Preparation by card tier](#preparation-by-card-tier) for when to rehearse.
The rehearsal itself is reason enough for a stand-in. Make the smallest change
that turns the card's own test green in a disposable copy of the base.

Admit the card only after every existing test its change can break has been
run against the stand-in, subject to the authorised exception below.
Run every command in `## Checks` as written against the stand-in, including
any regression loop. Beyond `## Checks`, run every other test that reads,
runs or exercises what the card changes against the stand-in.

Admit a card only after every contract it amends and the repo's unit suite,
where there is one, have run on the merged stand-ins, unless the operator
has authorised a coverage exception. Compiling a contract or applying its
patch does not count as a run. Record each command and result on the card,
and name any authorised coverage exception in the same sentence as the
gap to satisfy strict lint's `unrun-amendment` finding.

For each frozen test the card amends, search the repo's tests and cards
(`scripts/` and `stage-cards/` here) for its old digest. Run every test that
pins that digest against the stand-in.

Keep the stand-in uncommitted, as the worker's candidate will be. A check
that compares the tree with `HEAD` can fail on an uncommitted change.

If a test is green on the base and red on the stand-in, change the design
or name the amendment on the card, following
[Superseding frozen assertions](../autometta-oracle/SKILL.md#superseding-frozen-assertions).
Run that test again. Record each command with its base and stand-in exits.

If making a stand-in would take most of the worker's job, admission stays
blocked unless a bounded attempt or coverage exception is authorised under
[Keep proof proportional](../autometta-oracle/SKILL.md#keep-proof-proportional).
With that authority, record each test left unrehearsed on the card as a gap
with its reason.

## 3. Cold read by the other family

Hand the card, and nothing else, to a fresh session in the other model
family, read-only: "List every question you would have to ask before
starting, every criterion you could not produce evidence for from your
seat, and any contradiction between the card, its test and the repo. Your
seat is read-only. Failure to write temporary, build or cache files, to bind
a port or to find the card on the base branch reflects the limits of your
seat. These are not card defects. Report them separately under SEAT.
Reserve BLOCKERS for issues that would stop a dispatched verifier with the
card's declared flags."

From a Claude seat, use the manual dispatch pattern in `CLAUDE.md` with a
read-only sandbox. Collect one array element per nonempty resolver line,
since a reference can contain spaces:

    source op-refs.sh
    resolved_pairs="$(REPO_ROOT="$PWD" scripts/auth-route.sh codex)" && {
      auth_pairs=()
      while IFS= read -r pair; do
        if [ -n "$pair" ]; then auth_pairs+=("$pair"); fi
      done <<< "$resolved_pairs"
      op-fetch "${auth_pairs[@]}" -- codex exec -C "$PWD" --sandbox read-only \
        -m gpt-6.1-sol -c model_reasoning_effort=medium \
        "$(cat cold-read-prompt.txt)" </dev/null
    }

(add `--pass CODEX_HOME` when codex is in api mode). From a Codex seat:

    source op-refs.sh
    resolved_pairs="$(REPO_ROOT="$PWD" scripts/auth-route.sh claude)" && {
      auth_pairs=()
      while IFS= read -r pair; do
        if [ -n "$pair" ]; then auth_pairs+=("$pair"); fi
      done <<< "$resolved_pairs"
      op-fetch "${auth_pairs[@]}" -- claude -p "$prompt" </dev/null
    }

Several cards can share one cold read. Reuse an existing review for unchanged scope; a
follow-up should address only unresolved findings. Fold each material item into
the card or assign it explicitly as evidence work for a bounded attempt. A same-family subagent reads the way the author reads; if one is
all you can use, say so in the card's Surfacing concern.

If a folded item changes what a criterion requires, freeze it again as an
assertion or write it as a named verifier check.

Turn every gap the cold read names in the card or its test into a frozen
case or a verifier probe named on the card, with its input and expected
result. Do not leave a gap to the verifier's reading. A limit of the cold
reader's own seat belongs under SEAT and is not a gap.

## 4. Lint, then queue

If tools need private dependencies in the run worktree, declare
`- **Worktree dependencies:** local-copy` and run
`scripts/worktree-readiness.sh REPO CARD`. The command checks for a readable
source `node_modules` without copying or installing anything. A missing source
is reported and the card can still queue. Restore the source before dispatch.
The tick checks again and reports copy or unsafe symlink errors as runtime
deferrals. See [Worktree dependencies](../../docs/setup.md#worktree-dependencies).

Before queue review, run
`scripts/readiness-headroom.sh REPO CARD BATCH RETRY WORK_TICKS`.
Use nonnegative integer token estimates. CARD is one worker/verifier attempt,
BATCH is the planned batch including CARD (use CARD for a standalone stage),
and RETRY is additional estimated demand from the permitted retries. These
estimates and the retry allowance are distinct from recorded window spend,
which the helper reads from `state/budget.json`.

Estimate `WORK_TICKS` separately from tokens. Count each expected work tick
left to run in the current UTC day, including dispatch, in-flight supervision
and planned repairs. Exclude idle polls. There is no fixed charge per stage.
Five planned work ticks plus two for repairs give `WORK_TICKS=7`.

Report the effective token cap, recorded spend, remaining headroom and all
three token shortfalls to the operator before queue review. Include the work
tick forecast, with projected remaining ticks or the shortfall and the reset
time (`reset_at`, the next UTC midnight). For an earlier recorded window, only
the tick forecast starts from zero used. The token figures still use recorded
spend. A nonzero exit means the comparison is unavailable or invalid. A valid
shortfall exits zero. The forecast is advisory and grants no dispatch authority.
Only the operator can authorise a cap change or a drain. Reduce the proposed
scope or obtain that authority if the plan requires more headroom.

Pin Sol verification to `gpt-6.1-sol`. Strict lint flags another Sol
verifier on new cards. Sol 6.2 workers are unaffected. The release of Sol
6.3 triggers an operator review, with no automatic change of verifier.

For a new Astra role use `agent-whoami --model gpt-6.3-astra`. An
`astra-version` note identifies an older release. Check for a copied pin
before freezing a new card. Honour an explicit operator choice and leave
previously frozen roles alone unless a re-brief is authorised.

`scripts/card-lint.sh --strict <<card>>` must exit 0. It catches unfilled
placeholders, an open decision, a same-family pairing with no rationale,
missing budget lines or headings, Inputs that do not exist, deliverables
outside Path claims, absolute home paths, and a contract test that is
missing, names another card, carries a NONE marker or does not match its
digest. Under standard seating, lint also flags xhigh or max effort with
no `Effort approved` line (lower it per autometta-run-design section 2
unless the operator asked). Under strong seating, lint accepts `xhigh`
without that line and omits the `frontier-tier` NOTE. `max` still needs
approval and a frontier verifier still needs a reason.
A `frontier-tier` NOTE does not block: confirm the
pairing rationale says why the role needs Fable or Astra (high complexity
or UI work as worker; a judgement-heavy verification as verifier). Keep the
pin when it does; do not trade it down by default. Commit the final card and
oracle on the admission base and rerun `autometta card-test REPO CARD` from
that exact HEAD before queueing. Rerun if HEAD moves, including when a
prerequisite lands. Record the final replay revision in the preparation
receipt and review mismatches and any WARN about unavailable sandbox evidence.
Queue insertion reads the receipt and warns if it is absent, unreadable,
stale or contains a FAIL.

Declare each known seat gap with its cause using `- **Seat gap:** check N: CAUSE`.
Number the Checks rows from 1 in card order and use one declaration per
affected row. A sandbox mismatch earns GAP when the green Check passes on the
host, exits 1 in the sandbox and its complete output matches the declared
cause under card-test's evidence rules. Unrelated failures remain FAIL.
On either seat, a separate probe can prove that the declared Check's top-level
executable is absent when the command exits 127. A child returning 127 is FAIL.
The author must review each GAP as a preparation mismatch and record its
disposition before queueing, including any authorised coverage exception.
Queue insertion accepts GAP in an otherwise fresh passing receipt.

A check this review needed that lint does not make, a lint pass that
`add-stage.sh` then refused, or a template heading that misled the author
is a harness lesson: record it with `autometta-learning-log`.

## Done when

- `Open decisions: none` on the card.
- Every criterion names a seat and a command; baseline results and any
  operator-approved coverage exception are recorded without implying PASS.
- Claims closure done; its findings are in Deliverables and Path claims.
- Where regression rehearsal applies, every existing test the change can break
  has been run against the stand-in and each new red is designed out or named
  as an amendment. Each test left unrehearsed is a recorded gap with its reason
  under an authorised exception.
- The cold read has no unassigned material findings, and the card says which
  family read it. Known evidence tasks have a judging seat and a fail-closed verdict.
- Strict lint passes and the preparer has reviewed the card-test results.
