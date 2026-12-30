# Stage card 468: run-checks says which checkout it tests and refuses another worktree's card

## Metadata

- **Authored:** 2026-12-27
- **Orchestrator:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Worker:** GPT-6.3 Astra <gpt-6-3-astra@local>
- **Verifier:** Claude Opus 5.6 <claude-opus-5-6@local>
- **Base branch:** dev
- **Run branch:** autometta/468-checks-name-their-checkout
- **Source:** Weekly review, 27 December 2026.
- **Approval:** the operator, 27 December 2026, asked which weekly-review decisions they approve: "All as recommended (Recommended)". The scope recorded for this proposal: "run-checks shows or refuses a base checkout; verifier prompt names the worktree card".
- **Proposal:** P-20261227-9f9d
- **Capabilities:** orchestration
- **Path claims:** scripts/run-checks.sh, templates/verifier-prompt.md, scripts/checks-name-their-checkout-contract-smoke.sh
- **Worker effort:** medium
- **Verifier effort:** high
- **Verifier panel:** false
- **Recovery attempts:** 10
- **Recovery attempt:** 1
- **Amendment authority:** decide-and-flag
- **Pairing rationale:** Astra 6.3 at medium effort for a narrow change to one script and one sentence of a prompt. The operator asked for the stronger models while quota is plentiful (P-20261222-7aa8). Opus 5.6 checks from the other family. Both use subscription routes.
- **Open decisions:** none
- **Cold read:** GPT-6.1 Sol, 27 December 2026, at 927f8023; findings folded in

## Surfacing concern

The verifier dispatch names the stage card by its path in the subscriber checkout. `scripts/run-checks.sh` runs in the checkout that owns the card it is given (`card_checkout`). A verifier who joins the two gets the base's results and no warning.

It happened twice in batch 447. The verifiers of cards 454 and 456 each ran the Checks with the dispatch's path, tested the unmodified base, noticed, and ran them again on the run worktree. No false verdict is known, but nothing in the output would have shown one: the printed results name neither the checkout nor its commit.

## Objective

`scripts/run-checks.sh` never tests another worktree of the caller's repository unasked, and always says what it tested.

## Inputs (read these in your own context)

- `scripts/checks-name-their-checkout-contract-smoke.sh` (frozen). Read it first.
- `scripts/run-checks.sh`: `card_checkout`, `run`, `report` and `main`.
- `templates/verifier-prompt.md`: the comment at the top and item 6 of "Required method".
- `stage-cards/424-run-checks.md`: the table of what the command does, which still holds.

## Deliverables

1. `scripts/run-checks.sh`, as in the two tables below.
2. `templates/verifier-prompt.md`, two edits and no other:
   - In item 6, before the sentence that begins "Run the card's acceptance commands separately", add: "If the card names `scripts/run-checks.sh`, pass it the run worktree's copy of the card, since the path in "This dispatch" can test the base."
   - In the "Caching note" comment at the top, remove the sentence that begins "The SDK verifier route (verify-sdk.py) already enforces this split explicitly". The file is 15,964 bytes and a frozen test holds it to 16,000, so the added sentence needs the room. The two documents the comment names still say it.

The first line on standard output, whenever results are reported (exit 0, 1 or 3, in card mode and with `--plan`):

`checkout <absolute path of the checkout> at <full hash of its HEAD>`

A checkout with no commit yet says `no commit` for the hash. A refusal prints nothing on standard output, as now.

| The caller's current directory, with cards named as arguments | Behaviour |
| --- | --- |
| In the worktree that holds the cards, at any depth | Runs |
| In another worktree of the same repository, in either direction (base and run worktree) | Refused, exit 2, before any Check runs and before FILE is created or changed. This holds too when FILE already has every result. Standard error names both checkouts and gives the absolute path of the card's copy in the caller's worktree as the one to pass. |
| In a separate clone, in another repository, or in no repository | Runs |

Two worktrees are of the same repository when they share one common Git directory. `--collect` and `--plan` name their checkout with `--checkout`, so the refusal does not apply to them.

## Constraints

- No option or environment variable switches the refusal off. A caller who wants the base's results runs the command from the base.
- FILE keeps its format, and results already recorded in one stay usable.
- Everything else in card 424's table stays as it is.
- British English, no em dashes, and none of the words delve, leverage, seamless, robust.

## Checks

- red: bash scripts/checks-name-their-checkout-contract-smoke.sh
- green: bash scripts/run-checks-contract-smoke.sh
- green: bash scripts/merged-checks-contract-smoke.sh
- green: bash scripts/prompt-scratch-and-scope-contract-smoke.sh
- green: bash scripts/verifier-prompt-wording-contract-smoke.sh
- green: bash scripts/verifier-template-skew-contract-smoke.sh
- green: bash scripts/retry-waits-for-load-contract-smoke.sh
- green: bash scripts/timeout-retry-contract-smoke.sh
- green: bash scripts/loop-policy-docs-contract-smoke.sh

## Acceptance criteria

The worker and the verifier run every Check from the root of the run worktree, one at a time. Each exits 0 after the change. Named cases belong to Check 1.

1. **The output says what was tested.** The exact line: `names_checkout` for exit 1, on a first run and for a finished FILE reported again, `every_exit` for exits 3 and 0, `no_commit`, and `plan`.
2. **Another worktree's card is refused.** `refuses_base` and `refuses_other_way`: nothing runs, FILE is untouched, and both checkouts and the copy to pass are named.
3. **Ordinary calls still run.** `allows` and `plan`, and Checks 2 and 3 for the existing behaviour and the caller that uses `--plan`.
4. **The verifier is told.** `prompt`. The verifier reads the diff of the template: only the two edits of Deliverable 2, and the added sentence is true of the script as changed.
5. **No bypass.** The verifier reads the diff of the script and cites the line that refuses. No new option or environment variable is read.
6. **Scope.** A scope criterion measures the working tree against the run worktree's `HEAD`, new files included: `git diff --name-only HEAD` with `git status --short --untracked-files=all`. Only claimed paths changed, leaving out the harness's own `state` link and records. This list is the whole of the criterion. Put anything further in `additional_findings`.

## Contract test

- **Test file:** `scripts/checks-name-their-checkout-contract-smoke.sh`
- **Assertions digest:** `sha256:de544e2db0a5058c635773705b4a0c235181bb0c3040ffa3c87136587dabf2f7`
- **Oracle proof:** red on `8aa16f45`, exit 1, first `FAIL: 468-checks-name-their-checkout: names_checkout`: the first line does not give the checkout and its HEAD. A minimal stand-in (author scratch, not committed) passes all eight cases, on the host and in the Codex `workspace` sandbox. Of 22 single-rule mutants of it 21 are red, each in its own case. The other, a refusal that leaves out the caller's checkout, changes nothing a caller loses: the path of the copy to pass still holds it.
- **Residual risk:** `prompt` proves that the sentence is in the method, not that a verifier follows it. A verifier who ignores it is now refused, or shown the base's path in the first line. Running from a directory outside the repository with the base's card still tests the base, and says so.
- **Preparation receipt:** 27 December 2026, on the stand-in: 29 existing smokes that name `run-checks`, `merged-checks` or the verifier prompt pass. Two of them, `fire-ends-without-a-slow-repo` and `merged-checks`, first failed at a load above 250 and passed when run again at a load below 20. The ones not under Checks were left out because they read other parts of these files, and they are green here.

## Out of scope

- The path the dispatch gives for the stage card, which other steps rely on.
- The worker prompt: a worker is given the run worktree as its directory and has not made this mistake.
- Wording of the `Dispatch envelope` guidance in `skills/autometta-run-design/SKILL.md`.

## Budget

- **Preparation allowance:** Measured separately by the parent.
- **Worker wall-clock:** 45 minutes
- **Verifier wall-clock:** 45 minutes
- **Spend basis:** 3M cache-inclusive tokens per worker/verifier pair. Comparable: 424-run-checks, which wrote the script, measured 3.4M, and this is a smaller change to it. Initial attempt plus at most nine diagnosed repairs within existing caps.

## Dispatch envelope

The worker and the verifier each run the Checks with `scripts/run-checks.sh --out FILE stage-cards/468-checks-name-their-checkout.md` from the root of the run worktree, so that the card is the copy in the tree under test, and repeat the same call while it exits 3. FILE stays outside the deliverables: the worker's in its temporary directory, the verifier's in its evidence directory.

Record revision, command, exit and the printed result line for each Check. The verifier checks the frozen digest and the diff independently. Missing evidence, an edited frozen test or a change outside Path claims fails acceptance.

## Family-specific notes

Use Bash 3.2, Git and Python 3. Everything runs offline in temporary repositories, and no Check needs the process table, the network or a browser. A Codex role's directory for FILE is `$TMPDIR`.
