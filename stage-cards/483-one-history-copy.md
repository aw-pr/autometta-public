# Stage card 483: Card-test copies a repository's history once per run

## Metadata

- **Authored:** 2026-12-28
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/483-one-history-copy
- **Source:** Weekly review, 28 December 2026. Operator, asked whether to approve the fourteen proposals listed by id: "yes approve those 14".
- **Proposal:** P-20261227-3800
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Scope:** scripts/card-test.sh, docs/dispatch-contract.md, scripts/one-history-copy-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), which answers the frontier-tier note. Astra 6.3 at medium effort changes where one script clones from. Opus 5.6 judges from the other family that no verdict and no isolation is lost.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 28 December 2026, at ff29cf44; findings folded in

## Surfacing concern

`checkout` in `scripts/card-test.sh` makes a full transport clone of the subscriber for each replay: lint, the contract gate, the frozen test and each Check, on the host and again in the sandbox. Each one makes Git read and pack the whole history again. emergence-lab holds 2.6 GB of loose objects, and six cards replayed together there had not finished in ten minutes.

The proposal asks for a clone of depth 1. That gives wrong verdicts without saying so. At least fourteen smokes that cards here name in their Checks run `git show` on an old commit, and emergence-lab and promo-flow compare with old commits or a merge base. Without the history such a test fails, and an expected red that fails for that reason is recorded as PASS. Card-test cannot tell from a card which scripts read history.

So this card does not make shallow copies. One full copy per run saves nearly as much and keeps the whole history. Measured on emergence-lab on 28 December: one clone of the current branch's full history took 15 seconds, and a depth 1 clone took 2. Here, a further clone from such a copy took 0.04 seconds, against 1.1 from the repository.

## Objective

Card-test reads the subscriber's history once per run. Every replay still gets its own clone, with the full history and the same verdicts as today.

## Inputs (read these in your own context)

- `scripts/one-history-copy-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-test.sh`: `checkout` and what it calls, and the end of the script from `try: check_card()`.
- `scripts/card-test-phase-and-tmux-gap-contract-smoke.sh`: only `case_clone`.
- `docs/dispatch-contract.md`: the passage from "Commit the card and test on the intended dispatch base" to "Read the results in order".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/card-test.sh`: make one private copy of the subscriber's history, and clone every replay from it.
2. `docs/dispatch-contract.md`, in the passage named under Inputs: one sentence saying that the history is copied once per run and that each command still gets its own clone with all of it.
3. `scripts/one-history-copy-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

| Subject | Rule |
| --- | --- |
| The history copy | Made by Git's transport from the subscriber, once per run. It holds what a clone holds today: `HEAD`, every branch and tag, and all they reach. It borrows no objects from the subscriber |
| Each replay | A separate clone of that copy with its own object files: no hard links, no alternates. A Check that wrecks its clone reaches neither a later replay nor the subscriber. The clone's config names neither the history copy nor the subscriber |
| What a Check sees | As today: full history, the current branch and the tags, no remote-tracking refs, and the subscriber's remotes as card 471 left them. A commit that only another branch or a tag reaches can still be named by its ID |
| Kinds of subscriber | An ordinary checkout, a linked worktree, a detached `HEAD` on no branch, a repository with alternates and a shallow one all replay, as today |
| Where it lives | A temporary directory chosen as `checkout` chooses one, outside the subscriber and the controller homes. It is removed in the same way as a replay checkout, whether the run passes, fails or is stopped by SIGINT. SIGTERM ends card-test with no cleanup today, and that stays so |
| History that cannot be copied | The replay fails in the clone phase, as today. Card-test never falls back to a shorter history |

- `case_clone` in card 332's test makes every `git clone` from the third onwards fail, and requires lint and the contract gate to pass before that. Leave one `git clone` for each replay and make the history copy with other commands, such as `git init --bare` and `git fetch`. Without `--update-shallow`, a fetch from a shallow source exits 0 but sets no refs, and the clones then have no branch and a broken log.
- Card-test changes nothing in the subscriber's repository, `FETCH_HEAD` included. Only the receipt is written, under `state/`.
- Row names, statuses, exits, the receipt's fields and `--timeout` stay as they are.
- No change to an existing frozen test.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/one-history-copy-contract-smoke.sh
- green: bash scripts/one-history-copy-contract-smoke.sh history separate sources unreadable receipt
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-dependency-baselines-contract-smoke.sh
- green: bash scripts/card-test-gap-proof-contract-smoke.sh
- green: bash scripts/card-test-group-teardown-contract-smoke.sh
- green: bash scripts/card-test-phase-and-tmux-gap-contract-smoke.sh
- green: bash scripts/card-test-replay-and-codex-rules-contract-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- green: bash scripts/card-test-unavailable-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/server-start-and-remotes-contract-smoke.sh
- green: bash scripts/claimed-optout-conflict-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The history is read once (P-20261227-3800).** `once` counts the Git transports that read the subscriber in a whole run, and there is one. Its first host Check then takes the subscriber's objects away, and every later replay still passes.
2. **The verdicts are today's.** `history` reads an old commit, a commit only another branch reaches, one only a tag reaches, a merge base and the first commit. It also holds an expected red that a shorter history would turn green. `sources` replays a linked worktree, a repository with alternates and a shallow one, whose branch and log must still work.
3. **The copies are separate.** In `separate` a Check overwrites every object in its clone. The next replay and `git fsck` on the subscriber still pass. `history` finds every file under the subscriber's `.git` byte for byte as it was, `FETCH_HEAD` included.
4. **Failure and queueing.** In `unreadable` a missing object fails the run and no replay passes. `receipt` shows that `add-stage.sh` accepts the receipt. In every case but `history`, nothing is left in the temporary directory.
5. **The document says so.** `docs`, and the verifier reads the sentence for truth.
6. **By reading.** The verifier cites the line that removes the history copy, and confirms that an error or a SIGINT during a replay reaches it too. SIGTERM is not covered, as today. The verifier cites the line that takes the history copy out of each clone's remotes before a command runs. The verifier also confirms that no path makes a shallow copy of a subscriber that is not shallow.
7. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD` and `git status --short --untracked-files=all`. Outside `state/`, only the Scope paths changed.

The named cases and Checks settle criteria 1 to 5. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/one-history-copy-contract-smoke.sh`
- **Assertions digest:** `sha256:9bf32b4872c883724c6ee0ddf404caff449da550afd41a7d90174496d19fad16`
- **Oracle proof:** At `c9a50f9c` Check 1 exits 1. First failure, `once: Git read the subscriber's history 8 times`; `docs` fails too. The other five cases hold today's behaviour and pass on the base. All seven pass on a disposable stand-in. Fourteen single changes to it each turned at least one case red: `once` for a copy per replay and for a second read, `history` for a shallow copy, lost tags, lost side branches and a changed `FETCH_HEAD`, `separate` for hard links and shared objects, `sources` for a refused shallow source and a lost detached `HEAD`, `receipt` for a wrong base commit, `docs` for the missing sentence, and the check of the temporary directory for a copy left behind. `unreadable` goes red when a failed copy is replaced by a shallow one. Author scratch, not committed: `run2-483.log`.
- **Residual risk:** A run on a very large repository still pays for one full copy. The time saved is measured by hand, not frozen, because a time limit would fail on a busy host.
- **Preparation receipt:** Harness card. The twelve existing smokes in Checks 3 to 14 exit 0 on the stand-in. Every other smoke that runs card-test or reads `docs/dispatch-contract.md` was run on the stand-in for this card and 484 together, and exits 0. `scripts/superseded-status-smoke.sh` is red on the base and was not run. The other neighbours that lint lists do not run or read what this card changes, so they were neither rehearsed nor added. Usage recorded by the parent.

## Out of scope

- Keeping a history copy between runs, and any shared cache.
- Tidying a subscriber's loose objects.
- The sandbox a Codex worker's Checks run in, which is card 484.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3.5M cache-inclusive tokens per worker/verifier pair, from 3,479,767 tokens measured for the worker and verifier of card 376, a larger change to the same script and its neighbours. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, Git, jq, yq and Python 3. Repositories and the Codex sandbox launcher are fixtures. No network or live credentials.

## Amendment, 31 December 2026

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/one-history-copy-contract-smoke.sh` these expectations move:

- The `passes` helper: both rows PASS for every Check; now, for a green, `sandbox-check-N` PASS and no `check-N` row. The red in `history` still needs both.
- `once`: the fixture's `take.sh` took the subscriber's objects away only on the host and did nothing in the seat; it now does so wherever it runs, which is once, in the seat. The control, the single transport and the later replay are asserted as before.

The assertions digest moves from `sha256:838438d62040e75145424f3f5df965832901b303d7cd756369b9d6b72b7dd7b7` to `sha256:9bf32b4872c883724c6ee0ddf404caff449da550afd41a7d90174496d19fad16`.
