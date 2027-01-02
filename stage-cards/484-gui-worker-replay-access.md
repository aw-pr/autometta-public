# Stage card 484: Card-test gives a Requires GUI worker's Checks the access dispatch gives

## Metadata

- **Authored:** 2026-12-28
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/484-gui-worker-replay-access
- **Source:** Weekly review, 28 December 2026. Operator, asked whether to approve the fourteen proposals listed by id: "yes approve those 14".
- **Proposal:** P-20261227-d4ed
- **Capabilities:** orchestration
- **Dispatch:** serial
- **Depends on:** 483-one-history-copy
- **Scope:** scripts/card-test.sh, scripts/spawn-worker.sh, docs/dispatch-contract.md, scripts/gui-worker-replay-access-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8), which answers the frontier-tier note. Astra 6.3 at medium effort connects one replay to an existing rule. Opus 5.6 judges from the other family that no other card gains access.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 28 December 2026, at ff29cf44; findings folded in

## Surfacing concern

Dispatch runs a Codex worker without a sandbox when its card declares `Requires GUI`. `check_card` in `scripts/card-test.sh` replays a Codex worker's Checks under `:workspace` whatever the card says. On emergence-viewer card 107 the Swift compiler could not write its module cache there. Every green Check was reported FAIL, and every red Check passed for the wrong reason.

A seat gap cannot record this, because card-test accepts only known causes. About fifteen cards of that repository's next run would show the same false FAIL.

The proposal says that the verifier's side already does this. It does not: only `Requires host access` lifts the sandbox there.

## Objective

When a card declares `Requires GUI`, card-test replays its Codex worker's Checks with the access dispatch would give that worker.

## Inputs (read these in your own context)

- `scripts/gui-worker-replay-access-contract-smoke.sh` (frozen). Read it first.
- `scripts/card-test.sh`: `verifier_replay_profile` and `check_card`.
- `scripts/models.sh`: `resolve_codex_sandbox_decision`.
- `scripts/spawn-worker.sh`: `extract_requires_gui`, and in `main` the arguments and the lines that set `codex_sandbox`.
- `scripts/spawn-verifier.sh`: only `print_verifier_host_access` and its option in `main`, as the pattern to follow.
- `docs/dispatch-contract.md`: the passage from "Commit the card and test on the intended dispatch base" to "Read the results in order".

Do not read anything else unless you need to; keep your context lean.

## Deliverables

1. `scripts/spawn-worker.sh`: an option that prints whether `Requires GUI` lifts this card's Codex worker out of the sandbox, using `extract_requires_gui` and `resolve_codex_sandbox_decision`. It starts nothing, writes nothing and needs no credentials.
2. `scripts/card-test.sh`: ask that option for the profile of a Codex worker's Checks.
3. `docs/dispatch-contract.md`, in the passage named under Inputs: correct the sentence that says a Codex worker's Checks still use `:workspace`.
4. `scripts/gui-worker-replay-access-contract-smoke.sh`: authored and frozen with this card. It must pass; leave the file unchanged.

## Constraints

| Card with a Codex worker | Profile of the sandbox rows of its Checks |
| --- | --- |
| `Requires GUI` holds a value dispatch takes for true: `true`, `True`, `TRUE`, `yes` or `1` | `:danger-full-access`, and each row's reason names it |
| Any other value, or no line | `:workspace` |
| Two such lines | The first decides, as at dispatch |
| No true `Requires GUI`, but `AUTOMETTA_CODEX_SANDBOX` or the manifest names a wider sandbox | `:workspace`, as today |

- The rule stays in one place. Card-test does not list the true values or read the line itself, and does not take the answer from card-lint's `requires_fields`, which is a second copy.
- A card whose worker is Claude replays as today, and so do criterion commands.
- No change to `scripts/models.sh`, `scripts/spawn-verifier.sh`, `scripts/card-lint.sh` or an existing frozen test.
- Never start a real worker or a real Codex. The smoke puts a stand-in where the launcher goes.
- British English in prose, no em dashes.

## Checks

- red: bash scripts/gui-worker-replay-access-contract-smoke.sh
- green: bash scripts/gui-worker-replay-access-contract-smoke.sh not_gui claude_worker
- red/green after 483-one-history-copy: bash scripts/one-history-copy-contract-smoke.sh
- green: bash scripts/verifier-host-access-contract-smoke.sh
- green: bash scripts/card-test-replays-criterion-commands-contract-smoke.sh
- green: bash scripts/card-test-contract-smoke.sh
- green: bash scripts/card-test-replay-contract-smoke.sh
- green: bash scripts/card-test-gap-proof-contract-smoke.sh
- green: bash scripts/card-test-phase-and-tmux-gap-contract-smoke.sh
- green: bash scripts/card-test-unavailable-contract-smoke.sh
- green: bash scripts/declared-seat-gaps-contract-smoke.sh
- green: bash scripts/server-start-and-remotes-contract-smoke.sh
- green: bash scripts/sandbox-grants-smoke.sh
- green: bash scripts/sandbox-scope-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the checkout root, one at a time, and each exits 0 on the candidate. Named cases belong to Check 1.

1. **The worker's access is dispatch's (P-20261227-d4ed).** `gui` replays each true value, two lines, a narrower setting and a Codex verifier beside the Codex worker. The Check that needs access outside the workspace passes.
2. **Nobody else gains access.** `not_gui` covers the other rows of the table and a card that declares only `Requires network`. `claude_worker` covers a Claude worker beside a Codex verifier, with the line and without it.
3. **One rule.** `same_rule` adds a value to dispatch's rule in a copy of the scripts, and the replay follows it. The verifier also reads the diff and cites the line that asks `spawn-worker.sh`.
4. **The option has no side effects.** No case tests this, so it is a named reading duty. The verifier follows the option from the top of `scripts/spawn-worker.sh` to its return and cites three things: the line in `main` where it returns, the first later line that checks quota, resolves a credential, writes a file or launches a role, and each function it calls on the way, none of which does any of these.
5. **The document is true.** `docs`, and the verifier reads the corrected sentence against the code.
6. **Scope.** The verifier measures the working tree against the run worktree's `HEAD`, new files included, with `git diff --name-only HEAD` and `git status --short --untracked-files=all`. Outside `state/`, only the Scope paths changed.

The named cases and Checks settle criteria 1 and 2. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/gui-worker-replay-access-contract-smoke.sh`
- **Assertions digest:** `sha256:4870f676deb2fe6074a2fc52b13a819023bc034c27f838129604818ac348fe63`
- **Oracle proof:** At `c9a50f9c` Check 1 exits 1. First failure, `gui: true: the worker's Checks ran under [':workspace', ':workspace']`; `same_rule` and `docs` fail too. `not_gui` and `claude_worker` hold today's behaviour and pass on the base. All five pass on a disposable stand-in built on card 483's. Six single changes to it each turned their case red: always full access and a wider setting that counts (`not_gui`), never full access (`gui`), a Claude worker's card lifted too (`claude_worker`), the answer taken from card-lint (`same_rule`) and the old sentence (`docs`). Author scratch, not committed: `run2-484.log`.
- **Residual risk:** The smoke's launcher is a stand-in that records the profile, so it does not show that a real Codex accepts it. Card 354 already uses the same profile for a verifier.
- **Preparation receipt:** Harness card. Seventy smokes were run on the stand-in: those that run card-test, run or read `scripts/spawn-worker.sh`, or read `docs/dispatch-contract.md`, Checks 3 to 14 among them. Sixty-nine exit 0. `scripts/sdk-cache-smoke.sh` exits 2, `ANTHROPIC_API_KEY not set`, on the base and the stand-in alike. `scripts/dependency-graph-smoke.sh` and `scripts/superseded-status-smoke.sh` are red on the base and were not run. The other neighbours that lint lists carry Checks of earlier cards but do not run or read what this card changes, so they were neither rehearsed nor added. Usage recorded by the parent.

## Out of scope

- The Checks of a Codex verifier beside a Claude worker. Dispatch lifts that verifier's sandbox under `Requires GUI` too, and the replay does not. The proposal covers the worker only, and `claude_worker` freezes today's behaviour.
- `Requires network` and `Requires agent home`, which the replay does not grant.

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

Card 503 implements P-20261229-9972, approved by the operator with "yes to all as recommended, card the trigger and standing yes". In `scripts/gui-worker-replay-access-contract-smoke.sh`, the `claude_worker` case with `Requires GUI` now expects `:danger-full-access` in place of `:workspace` because the Checks replay follows the GUI access dispatch grants the Codex verifier. This supersedes what criterion 2 and the Constraints of card 484 say of a Claude worker's card. The assertions digest moves from `sha256:76b949f92e026fd010964eafe124111db3a98f003abc8a91bf15e5e560b4d07e` to `sha256:74b61711926f078bb021c093313464514cae10888f8490a2d8b47beb3bd33fb8`.

The operator's tuning change of 31 December 2026, made in chat, has card-test run a Check once where one run settles it. A green Check with no declared seat gap that passes in the Codex sandbox is no longer run on the host, so it has a `sandbox-check-N` row and no `check-N` row. A green that does not pass there runs in the sandbox, on the host and in the sandbox again. In `scripts/gui-worker-replay-access-contract-smoke.sh` these expectations move:

- Control: host rows `check-1` and `check-2` PASS; now `check-2`, the red.
- Under full access: 2 sandbox runs and a host row for the green; now 2 sandbox runs and no `check-1` row.
- Under `:workspace`: 2 sandbox runs; now 3, and `check-1` is still PASS.

The assertions digest moves from `sha256:74b61711926f078bb021c093313464514cae10888f8490a2d8b47beb3bd33fb8` to `sha256:4870f676deb2fe6074a2fc52b13a819023bc034c27f838129604818ac348fe63`.
