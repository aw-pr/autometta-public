# Stage card 476: A stale verifier prompt refuses the queue

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/476-stale-verifier-prompt-refuses-queue
- **Source:** Weekly review, 27 December 2026. Operator, asked which weekly-review decisions they approve: "All as recommended (Recommended)". Scope in the ledger: "policy yes: refuse to queue a run while the repo's verifier prompt is out of date".
- **Proposal:** P-20261225-baef
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Path claims:** scripts/add-stage.sh, scripts/vendor-set.sh, scripts/stale-verifier-prompt-refuses-queue-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), so Astra 6.3 takes a narrow admission rule at medium effort. Opus 5.6 judges from the other family that the refusal has no quiet way round and stops nobody else.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at 3598d352; findings folded in

## Surfacing concern

A subscriber holds its own copy of `templates/verifier-prompt.md`, and `scripts/spawn-verifier.sh` renders the copy committed at the dispatch base. When that copy is old, a rule that has landed in Autometta does not reach the subscriber's verifiers. On 22 December 2026 emergence-lab ran card 223 that way: the tick logged `stale vendor: ... dispatch continues` on every scan, and both verifications met a limit that card 265 had already removed (P-20261225-baef).

`scripts/add-stage.sh` never looks at the prompt. The operator approved a refusal at the queue. The tick's own warning stays a warning.

## Objective

`add-stage.sh` refuses a card while the verifier prompt the repository would dispatch with is out of date, and says how to put it right.

## Inputs (read these in your own context)

- `scripts/stale-verifier-prompt-refuses-queue-contract-smoke.sh` (frozen). Read it first.
- `scripts/add-stage.sh`: `main`.
- `scripts/vendor-set.sh`: `autometta_only_filled_placeholders` and `autometta_vendor_drifted_files`.
- `scripts/resolve-root.sh`: `autometta_resolve_root`. `scripts/subscribers.sh` already sources it.
- `scripts/spawn-verifier.sh`: only the block that sets `prompt_base` and `template_path`.
- `scripts/refresh-repo.sh`, to read only: what it installs and when it refuses.

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/add-stage.sh`, with any shared helper in `scripts/vendor-set.sh`. The prompt compared is `templates/verifier-prompt.md` as committed at the repository's `HEAD`. It is compared with the same file in the root that `autometta_resolve_root` gives, which is the one `refresh-repo` installs from.

| Repository | Committed prompt | Result |
| --- | --- | --- |
| Has `.autometta-vendor`, in the working tree or at `HEAD` | Same as Autometta's, or differs only in filled placeholders by the existing rule | As today |
| Same | Differs, or Autometta's copy is missing | Refused |
| Same | Git cannot answer: any Git command fails, or the prompt is listed and cannot be read | Refused |
| No stamp, and holds `scripts/vendor-set.sh`: Autometta or a build clone | Any | As today, nothing printed |
| No stamp, any other repository | Differs | Queued, with one line on stderr beginning `WARN ` that names the file |
| No stamp, any other repository | Same as Autometta's | As today, nothing printed |
| No stamp, any other repository | Git cannot answer, for example with no commit yet | As today |
| Any | Not committed: `git ls-tree HEAD -- templates/verifier-prompt.md` succeeds and prints nothing. The verifier then uses Autometta's own | As today, nothing printed |

2. The refusal exits 1 before anything is written to the queue, with and without `--locked`. It releases a lock `add-stage.sh` took and leaves the controller's alone. Its line on stderr names `templates/verifier-prompt.md` and the way out:

| Working copy of the prompt | The line says |
| --- | --- |
| Also out of date | Run `autometta refresh-repo REPO`, with the path given to `add-stage.sh`, then commit the refreshed files |
| Already current, so refreshed and not committed | Commit it. `refresh-repo` is not named, because it refuses uncommitted vendored files |

   When the stamp is at `HEAD` but not in the working tree, the line first says to run `git -C REPO restore --staged --worktree .autometta-vendor`, because `refresh-repo` skips a repository with no stamp on disk. That command serves both a deleted file and `git rm`. When Git cannot answer, the line says that the committed prompt cannot be read.

3. `scripts/stale-verifier-prompt-refuses-queue-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

- A stage already in the queue is still answered with `exists:`, whatever the prompt.
- Only the verifier prompt refuses. Another stale vendored file changes nothing here.
- No setting, flag or variable switches the refusal off.
- No change to `scripts/tick.sh`, `scripts/refresh-repo.sh`, `scripts/spawn-verifier.sh` or any other frozen test. Stages already queued still dispatch.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/stale-verifier-prompt-refuses-queue-contract-smoke.sh
- green: bash scripts/stale-verifier-prompt-refuses-queue-contract-smoke.sh controls
- green: bash scripts/refresh-smoke.sh
- green: bash scripts/vendor-staleness-smoke.sh
- green: bash scripts/vendor-skew-contract-smoke.sh
- green: bash scripts/add-stage-waits-for-the-lock-contract-smoke.sh zero controls
- green: bash scripts/card-digest-at-queue-contract-smoke.sh
- green: bash scripts/worktree-readiness-contract-smoke.sh
- green: bash scripts/gate-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **Refusal and remedy (P-20261225-baef).** `refused_until_refreshed` is refused, follows the printed advice with the real `refresh-repo.sh`, is refused again until the commit, and is then queued. `stamp_deleted` removes the stamp from the working tree, with and without `git rm`, and follows its advice the same way. `locked` covers `--locked` and the contents of the controller's lock.
2. **What is compared.** `which_autometta` sets a configured root whose prompt differs from the script's own tree, and one with no prompt. `unreadable` deletes the committed prompt's object, and then leaves `HEAD` on a branch with no commit.
3. **Who is not refused.** `unstamped` is queued with one `WARN ` line. `controls` holds the rows of the first table that stay as today, a stale file other than the prompt, an edited working copy over a current commit, and a duplicate.
4. **By reading.** The verifier cites the lines that show there is no switch for the refusal, and that in a stamped repository every Git failure on the way to the prompt refuses.
5. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD` and `git status --short --untracked-files=all`. Outside `state/`, only claimed paths changed.

The named cases and Checks settle criteria 1 to 3. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/stale-verifier-prompt-refuses-queue-contract-smoke.sh`
- **Assertions digest:** `sha256:99de2ad51b8531453da464a15894589af0d872f9e81555d6b6ba6409494fb4b8`
- **Oracle proof:** At `8aa16f45` Check 1 exits 1. First failure, `refused_until_refreshed: stale prompt: add-stage exited 0, not 1: ['added: 01-first']`. `locked`, `stamp_deleted`, `unreadable` and `which_autometta` fail the same way, and `unstamped` because no line is printed. `controls` holds what must go on being queued and passes on the base. All seven cases pass on a disposable stand-in. Eighteen single changes to it each turned their named case red. Author scratch, not committed: `seq2.log`, `grp2.log`.
- **Residual risk:** `refresh-repo` refuses while a stage is in flight, so a subscriber whose prompt goes out of date during a run cannot take another card until its running stage ends. An unstamped repository keeps its own prompt with a warning only: fin-ops changed its copy on purpose, and adopting the stamp there would overwrite it.
- **Preparation receipt:** Harness card. Callers of `add-stage.sh` read: `bin/autometta` and `phat-controller.sh queue-card`. Base red, stand-in green and mutants recorded. `scripts/refresh-smoke.sh`, `scripts/enqueue-tick-smoke.sh`, `scripts/serial-claims-contract-smoke.sh` and Checks 6 to 9 exit 0 on the final stand-in. Checks 4 and 5 and `scripts/fleet-ticker-smoke.sh` exit 0 on the one before the cold read's changes, which did not touch what they run. `scripts/dependency-graph-smoke.sh` exits 1 on the base and on the stand-in and is not a Check. The other smokes that call `add-stage.sh` queue into fixtures with neither a stamp nor a differing committed prompt, so they take the first or last row of the first table and are left out. Usage recorded by the parent.

## Out of scope

- `docs/setup.md` and `MANUAL.md`, which describe `add-stage`. The orchestrator adds the refusal there after landing.
- The tick's `stale vendor` line, and refreshing a subscriber automatically.
- `phat-controller.sh queue-card`, which calls `add-stage.sh --locked` and reports a refusal as a failure, with the reason in its log.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 40 minutes
- **Verifier wall-clock:** 40 minutes
- **Spend basis:** 2.5M cache-inclusive tokens per worker/verifier pair, for one admission rule and nine Checks. 405-add-stage-waits-for-the-lock, one rule in the same script, landed on its first attempt for 2.55M tokens. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

Run the Checks with `scripts/run-checks.sh --out FILE CARD`, where CARD is this card's copy inside the tree under test (the run worktree), and repeat the same call while it exits 3. Keep FILE outside the deliverables. Colours describe the base; the candidate must exit 0 on every Check. Record revision, command, exit and the printed result line for each. The verifier checks the frozen digest and the diff independently. Missing evidence or an altered frozen test fails acceptance.

## Family-specific notes

Bash, Git, jq, yq and Python 3. Subscribers and controller homes are disposable. No network or live credentials.
