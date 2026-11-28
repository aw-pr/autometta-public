# Stage card 195: A tail never reaches its verifier without its landed head, wherever its worker exits

## Metadata

- **Authored:** 2026-11-28
- **Orchestrator:** Claude Fable 5.2 <claude-fable-5-2@local>
- **Worker:** Claude Opus 5.5 <claude-opus-5-5@local>
- **Verifier:** GPT-6.2 Astra <gpt-6-2-astra@local>
- **Base branch:** dev
- **Run branch:** autometta/195-tail-verifier-waits-for-its-rebase
- **Supersedes:** 194-ready-siblings-land-in-order
- **Proposal:** P-20261125-be8f
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 2
- **Recovery attempt:** 1
- **Dispatch:** serial
- **Pairing rationale:** Opus 5.5 at medium made both of 194's repairs correctly, and Astra at high found each remaining edge, a judgement-heavy cross-family verification of landing order in `scripts/tick.sh`. The operator kept this pairing for 194's repairs on 27 November 2026 and this card continues that work.
- **Open decisions:** none
- **Cold read:** Codex GPT-6.2 Sol, read-only, 28 November 2026, 64,759 tokens. Its material findings are folded in: the verifier's fixture matrix, the review of the change against attempt 3 and against the dispatch base, the bounds on liveness readings, and what the frozen test asserts as against what stands from attempt 3.

## Surfacing concern

Stage 194 pairs ready siblings on a proven base and lands every pipeline pair head first. Each of its three attempts passed the frozen oracle (37 fixtures) and the six regression smokes in both seats, and each failed independent verification on a narrower edge: renames and a missing head tip, then a stale pair phase, then one race inside a single fire. 194 is parked at its three-attempt cap. Its work is preserved at `wip/194-ready-siblings-land-in-order-attempt-3` (`a0fdc21f638e72716296f493f056387ff1fc7ee3`).

The remaining race is in the tick's fire function. `pipeline_prepare_tail_rebase` reads the tail's worker as running and returns 2, so the rebase onto the landed head and the file-overlap check are deferred (`scripts/tick.sh` 2035 to 2039 on attempt 3's tree). The caller stops only on 1 (4250 to 4256). If the worker exits before the same fire reads its liveness again (4396), that fire dispatches the tail's verifier (4783) on a tree without the head's change. The verdict is `state/uat/194-ready-siblings-land-in-order/attempt-3/verifier.json`, criterion 2. Nothing wrong reached the base in its reproductions: a same-file tail was still held at landing and a disjoint tail landed correctly. The cost is a verification spent on the wrong tree, and a late hold in place of the stall before the verifier that row L3 requires.

Preparation for this card found the race is wider than the verdict's fixture, which landed the head with `merge-awaiting`. It is reached whenever the head lands while the tail's worker is still running, the tick's own fast-forward included, and that is the ordinary pipeline flow. The frozen test below makes the tail worker exit straight after each liveness reading the tick takes in one fire. On attempt 3's work it fails at the exits after the first and second readings in all five cases, and passes when the worker outlives the fire.

This card lands 194's preserved work with that one repair. It applies P-20261127-75a5 to an actor the repository lock does not order, the worker's exit: the rule is stated for every point at which that exit can fall, with a frozen assertion for each point.

On 28 November 2026 the operator approved this card as written, in answer to four numbered questions: the acceptance scope of criterion 2, where attempt 3's passing findings stand and verification widens only where the change leaves the named files and functions; the pairing of an Opus 5.5 worker at medium with an Astra verifier at high; the limit of two attempts and 16M tokens; and leaving 183, 191 and 193 parked. Their words: "yes to all four, queue it".

## Objective

194's preserved work lands with one repair: once a pair's head has landed, its tail's verifier is never given a tree without the head's change, wherever in a fire the tail's worker exits.

## Rules

The Rules section of `stage-cards/194-ready-siblings-land-in-order.md` binds this card in full: the order link, the three landing paths, and tables A, F and L. The verifier judges against those rules and the row below. A finding outside them fails the card only when it breaks one of them.

| Row | Situation | Result |
| --- | --- | --- |
| L19 | H has landed, by the tick's fast-forward or by `merge-awaiting`, while T's worker is still running. T's worker then exits at any moment, including between two liveness readings of one fire | As L1 and L3, wherever the exit falls. A file-disjoint T reaches its verifier on a tree that holds H's landed change, and lands after H. A T that changed a file H's landed diff changed stalls before its verifier, naming the file. A fire that leaves T's worker running dispatches no verifier for T |

A file H renamed counts under both its old and its new name, as 194's attempt-2 re-brief has it. That rule lives in the path comparison attempt 3 already carries, which this card does not change.

## Inputs (read these in your own context)

- `stage-cards/194-ready-siblings-land-in-order.md` (Rules, and the three re-briefs)
- `state/uat/194-ready-siblings-land-in-order/attempt-3/verifier.json`
- `scripts/tick.sh`
- `scripts/tail-liveness-contract-smoke.sh`
- `scripts/ready-siblings-landing-contract-smoke.sh`
- `docs/dependency-graph.md`

Do not read anything else unless you need to; keep your context lean.

## Deliverables

Start from 194's attempt 3. Apply its preserved change as a patch onto the dispatch base: `git diff a0fdc21f638e^ a0fdc21f638e | git apply`. It applied cleanly to dev on 28 November 2026 (`1c76aea`), and no commit since `09bf4ae` touches its eleven files. Do not check out whole files from that commit. This card and both frozen tests are already in the dispatch base; keep them as they are.

1. `scripts/tick.sh` meets row L19. The change stays inside `_process_repo_locked`, between the tail rebase step and the verifier dispatch, and `pipeline_prepare_tail_rebase`. The fire that defers a tail's rebase still runs every check that sits between that step and the worker check today, the api-error, silence and wall-clock stall checks among them: do not return before them. Reproduce the race red before the change and green after it with `scripts/tail-liveness-contract-smoke.sh`, and cite both outputs in the envelope. An envelope without them is incomplete.
2. `docs/dependency-graph.md` states row L19 for an operator in one or two sentences, in the paragraph that describes the tail rebase before the verifier.
3. These nine files arrive with the patch and stay exactly as attempt 3 left them: `docs/dispatch-contract.md`, `docs/tick-loop.md`, `schemas/state.yaml.json`, `scripts/add-stage.sh`, `scripts/phat-controller.sh`, `scripts/pipeline-pair-smoke.sh`, `scripts/ready-siblings-ordering-smoke.sh`, `skills/autometta-run-design/SKILL.md` and `templates/stage-card.md`.

A change to any file in item 3, to another part of `scripts/tick.sh`, or to a file outside these eleven needs a sentence in the envelope saying why, and it widens verification under criterion 2.

## Constraints

Every constraint of card 194 holds: prior frozen contracts stay unchanged, 187's frozen smoke stays untouched and red by design, and role boundaries, subscription routes, existing caps, the quota, budget and network gates and every behaviour 194's tables mark "as today" are preserved. No conflict is ever resolved headlessly. The run worktree's state link is never staged, committed or removed from a live run worktree. Paths in committed material are repo-relative.

Agent liveness is read with the shell's `kill -0`, as today; the frozen test schedules the worker's exit at that reading. A fire that finds the tail's worker running reads it at least once and at most eight times, because the test runs one exit point per reading and fails outside that range. A fire does not sleep, poll or retry to wait for a worker. A tail worker that is still running after its head has landed is stalled by the api-error, silence and wall-clock checks exactly as today. An unpaired stage, and a tail whose head has not landed, behave as they do on attempt 3's tree.

## Acceptance criteria

The verifier will check each of these. Failure of any one is a failure of the stage.

1. Both seats run the frozen test `bash scripts/tail-liveness-contract-smoke.sh` and it exits 0. Both seats also run 194's frozen oracle `bash scripts/ready-siblings-landing-contract-smoke.sh`, unchanged at `sha256:80898b9b7af1d00c2e5bb56affb4a9626af612f9fbb656a645fd44e54a19922b`, and the six regressions `bash scripts/pipeline-pair-smoke.sh`, `bash scripts/serial-claims-contract-smoke.sh`, `bash scripts/landing-rebase-smoke.sh`, `bash scripts/phat-controller-smoke.sh`, `bash scripts/ready-siblings-ordering-smoke.sh` and `PATH="$(brew --prefix jupyterlab)/libexec/bin:$PATH" bash scripts/dependency-graph-smoke.sh`; each exits 0. Run those six with `AUTOMETTA_HOME="$(mktemp -d)"`, because not all of them isolate the controller home themselves (P-20261126-a2e5). Both frozen tests need a Python with `jsonschema` and `yaml`: the default `python3`, or the JupyterLab interpreter, which they find themselves. Baseline, 28 November 2026: on `1c76aea` the new test is red in every case at setup, because admission refuses the opted-in head, and 194's oracle is red there as its card records. With attempt 3's work applied the new test is red at exactly ten exit points and 194's oracle is green. Seat check: on 28 November 2026 a Codex GPT-6.2 Sol session under workspace-write ran the new test on the throwaway reference tree to exit 0 in 1 minute 41 seconds, with no sandbox denial.
2. The independent verifier reproduces row L19 with fresh disposable fixtures of its own, through real worktrees and the tick's own fire function, with the tail's worker exiting between two liveness readings of one fire. It covers at least the five combinations the frozen test runs: the head landed by the tick's fast-forward with a same-file and with a disjoint tail, and the head landed by `merge-awaiting` with a same-file tail, a tail on the old name of a file its head renamed, and a disjoint tail. Further combinations are at its discretion. It confirms that a tail worker still running after its head has landed is still stalled by the api-error, silence and wall-clock checks. It validates the full state after each transition against the schema. It lists every path the run tree changes against the dispatch base and confirms none lies outside the eleven files of Deliverables, the envelope and evidence under `state/` aside. It reads `git diff a0fdc21f638e` for those eleven files and confirms the change against attempt 3 stays inside the files and functions Deliverables 1 and 2 name. Attempt 3's passing findings stand for everything outside that change: criteria 1 and 3 of card 194 and the reproductions F2, F4, L5 to L8, L10, L13, L14, L16 and L17, the rename comparison among them. Where the change leaves those files or functions, the verifier repeats the affected rows of 194's criterion 2.
3. The verifier reads the sentences added to `docs/dependency-graph.md` as an operator would and confirms they agree with row L19 and with the rest of that section.

The worker cites the outputs of both frozen tests and the six smokes in its envelope. The verifier records commands and observations for every criterion.

## Contract test

- **Test file:** `scripts/tail-liveness-contract-smoke.sh`
- **Assertions digest:** `sha256:fdabce7be2ad2d58d69864d7647b24adb2af878d88adc2b990617fe93f986953`
- **Oracle proof:** On `1c76aea` the test fails in every case at setup, because admission refuses the opted-in head. With attempt 3's work applied it fails at exactly ten exit points: the exits after the first and the second liveness reading, for a head landed by the tick with a same-file or a disjoint tail, and for a head landed by `merge-awaiting` with a same-file, a renamed or a disjoint tail. The overlapping tails reached their verifier, and the disjoint tails were verified on a tree without the landed head. The five runs in which the worker outlives the fire pass there, and so does the stall guard. A throwaway reference, attempt 3's work plus ten lines in `scripts/tick.sh` that end the fire at the worker check when the rebase was deferred, passed every case, 194's oracle and the six regressions. A second throwaway, which returns straight after the deferred rebase, passes every exit point and fails only the stall guard: a tail worker past its wall clock was never stalled. Both are kept out of the dispatch baseline. The test asserts row L19 for a tail on its head's file, a tail on the old name of a renamed file, and a disjoint tail; a tail on the new name of a renamed file rests on attempt 3's standing findings under criterion 2. Outputs are under `state/uat/195-tail-verifier-waits-for-its-rebase/preparation/`.

## Out of scope

Chaining, the legacy Gate path and the other items card 194 excludes. A requeue that keeps an old awaiting integration (P-20261127-6383). Reducing the liveness readings a fire takes, and the readings of an unpaired stage. A process id reused by another process.

## Budget

- **Worker wall-clock:** 60 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 8M cache-inclusive tokens for one worker and verifier attempt, against 194's repair attempts of 7.0M and 9.6M with this pairing; up to 16M across the two allowed attempts. The new frozen test takes about two minutes on a quiet machine, and 194's oracle about three. Preparation is recorded separately.

## Dispatch envelope

Worker writes `state/envelopes/195-tail-verifier-waits-for-its-rebase.json`. Verifier writes `state/verifiers/195-tail-verifier-waits-for-its-rebase.json`.

## Family-specific notes

The Codex verifier runs under workspace-write. Both frozen tests write only under their own temporary directory and export a temporary `AUTOMETTA_HOME`, so they touch no live controller state. They need no network and no GUI. The new test replaces the shell's `kill` inside its own process to schedule the fixture worker's exit, and signals nothing it did not start.
